import Foundation

#if canImport(Glibc)
  import Glibc

#elseif canImport(Android)
  import Android
#elseif canImport(Darwin)
  import Darwin
#endif

/// What the signal handler needs of the try running on a thread, made ready before the try: what
/// to say, and the running file to mark, where. Plain memory, so the handler only reads it and
/// calls `write`, both safe in a signal handler.
struct Armed {
  /// proptastic's line, as bytes, and how many.
  var message: UnsafeMutablePointer<UInt8>
  var count: Int
  /// The running file, open for writing, and where its `crashed` line goes.
  var file: Int32
  var end: off_t
}

/// The signal handler that names a try that traps (S10). Swift has no unwinding: an index out of
/// range, a force unwrap of `nil` or a failed `precondition` ends the process with `SIGILL` on
/// x86-64 and `SIGTRAP` on arm64, and C's traps with `SIGABRT`, `SIGSEGV` or `SIGBUS`. Installed
/// once, the first time a property keeps a running file, it says proptastic's line for the try
/// running on the thread that trapped, marks that try's file `crashed`, then hands the signal on
/// to the handler that was there before, Swift's backtracer, whose crash report follows. A signal
/// the process sent itself, as `raise` and `abort` send one from a worker thread on Darwin, can
/// reach any thread: it's put down to the try armed last.
enum Signals {
  /// The signals a trap ends a process with.
  static let caught = [SIGILL, SIGTRAP, SIGABRT, SIGSEGV, SIGBUS]

  /// Each thread's armed try, nil between tries.
  static let slot: pthread_key_t = {
    var key = pthread_key_t()
    pthread_key_create(&key, nil)
    return key
  }()

  /// The handler each signal had before, by its number.
  nonisolated(unsafe) static let previous: UnsafeMutablePointer<sigaction> = {
    let actions = UnsafeMutablePointer<sigaction>.allocate(capacity: 32)
    actions.initialize(repeating: sigaction(), count: 32)
    return actions
  }()

  /// Installs the handler, the first time it's asked.
  static let installed: Void = {
    _ = slot
    var action = sigaction()
    #if canImport(Glibc)
      action.__sigaction_handler.sa_sigaction = onTrap
    #elseif canImport(Android)
      action.sa_sigaction = onTrap
    #else
      action.__sigaction_u.__sa_sigaction = onTrap
    #endif
    action.sa_flags = SA_SIGINFO | SA_ONSTACK
    for signal in caught {
      sigaction(signal, &action, previous + Int(signal))
    }
  }()

  /// The try armed last in the process, while it runs: what a signal the process sent itself is
  /// put down to when the thread it reaches has no try of its own.
  static let last = LastArmed()

  /// Runs `body` with `armed` the thread's try, and the process's last, so a trap in it is named
  /// and marked.
  static func around(_ armed: UnsafeMutablePointer<Armed>, _ body: () -> Void) {
    pthread_setspecific(slot, armed)
    last.arm(armed)
    body()
    last.disarm(armed)
    pthread_setspecific(slot, nil)
  }

  /// The try a signal is put down to: the thread's own, `thread`; else, for a signal the process
  /// sent itself, `last`, the one armed last.
  static func owner(
    thread: UnsafeMutableRawPointer?, sentItself: Bool, last: UnsafeMutableRawPointer?
  ) -> UnsafeMutableRawPointer? {
    thread ?? (sentItself ? last : nil)
  }

  /// Puts back the handler that was there before for `signal`, so it takes the signal next: a
  /// fault's instruction runs again once this handler returns, and faults again, with the details
  /// that handler reads, Swift's backtracer among them; a signal sent, or raised as `abort` raises
  /// one, is raised again, held until this handler returns. Where there was none before, either
  /// ends the process.
  static func handOn(_ signal: Int32, fault: Bool) {
    sigaction(signal, previous + Int(signal), nil)
    if !fault {
      raise(signal)
    }
  }
}

/// Says proptastic's line for the thread's armed try and marks its file, then hands the signal on.
private func onTrap(
  _ signal: Int32, _ info: UnsafeMutablePointer<siginfo_t>?, _ context: UnsafeMutableRawPointer?
) {
  let fault = Signals.isFault(info, context)
  let sentItself = Signals.sentItself(fault: fault, sender: Signals.sender(of: info), me: getpid())
  if let raw = Signals.owner(
    thread: pthread_getspecific(Signals.slot), sentItself: sentItself, last: Signals.last.armed)
  {
    let armed = raw.assumingMemoryBound(to: Armed.self).pointee
    _ = write(2, armed.message, armed.count)
    _ = pwrite(armed.file, crashedBytes, crashedCount, armed.end)
  }
  Signals.handOn(signal, fault: fault)
}

/// The `crashed` line as bytes, made, with their count, before any handler reads them: a global
/// is made the first time it's read, which a signal handler mustn't be the one to do.
nonisolated(unsafe) private let crashedBytes: UnsafeMutablePointer<UInt8> = {
  let bytes = Array(Running.crashedLine.utf8)
  let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count)
  buffer.initialize(from: bytes, count: bytes.count)
  return buffer
}()

/// How many bytes the `crashed` line is.
private let crashedCount = Running.crashedLine.utf8.count

/// One run's running file, kept open, and what the handler says should one of its tries trap.
/// Before each try it writes which try runs and arms the thread; after it, disarms; and when the
/// run ends, deletes the file, as no try of it trapped. The file is closed, and what the handler
/// reads freed, when the watch goes.
final class Watch: @unchecked Sendable {
  private let file: URL
  private let at: String
  private let handle: FileHandle
  /// What the handler reads, `Armed` and the message's bytes after it, in one block of memory
  /// that lives as long as the watch.
  private let storage: ManagedBuffer<Armed, UInt8>
  private let armed: UnsafeMutablePointer<Armed>
  /// How many of the choices the try has drawn are in the file, and where they end.
  private var drew = (count: 0, end: 0)
  /// How many times it has cut the file short, which takes as long as three writes: only where the
  /// text it writes ends before the last did.
  private(set) var cuts = 0

  /// Watches the property at `at`, `fileID:line`, its file `file`, saying `message` should a try
  /// trap; nil when the file can't be opened, as files never fail a test.
  init?(file: URL, at: String, message: String) {
    _ = Signals.installed
    _ = (crashedBytes, crashedCount)
    try? Folder.make(file.deletingLastPathComponent())
    let descriptor = open(file.path, O_CREAT | O_TRUNC | O_WRONLY, 0o644)
    guard descriptor != -1 else { return nil }
    handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    let bytes = Array(message.utf8)
    storage = ManagedBuffer.create(minimumCapacity: bytes.count) { storage in
      storage.withUnsafeMutablePointerToElements { message in
        message.initialize(from: bytes, count: bytes.count)
        return Armed(message: message, count: bytes.count, file: descriptor, end: 0)
      }
    }
    armed = storage.withUnsafeMutablePointerToHeader { armed in armed }
    self.file = file
    self.at = at
  }

  /// Runs `body` as `trying`, written first, the thread armed while it runs.
  func around(_ trying: Trying, _ body: () -> Void) {
    write(Array(Running(at: at, trying: trying).text.utf8), at: 0)
    drew = (0, "at=\(at)\nchoices=".utf8.count)
    Signals.around(armed, body)
  }

  /// Writes the choices of the try that's running, one given its choices, as those it has `drawn`
  /// and then `next`: for one that goes on past what it was given, so a trap in it replays all it
  /// had drawn. It writes only what's new since it last did, as a long walk goes on at each step.
  func goesOn(_ drawn: [Choice], _ next: [Choice]) {
    var text: [UInt8] = []
    for choice in drawn[drew.count...] { choice.write(to: &text) }
    let since = drew.end
    drew = (drawn.count, since + text.count)
    for choice in next { choice.write(to: &text) }
    text[text.count - 1] = UInt8(ascii: "\n")
    write(text, at: since)
  }

  /// Writes `text` over the file from `start` on, as all there is from there.
  private func write(_ text: [UInt8], at start: Int) {
    let end = off_t(start + text.count)
    _ = pwrite(handle.fileDescriptor, text, text.count, off_t(start))
    if end < armed.pointee.end {
      _ = ftruncate(handle.fileDescriptor, end)
      cuts += 1
    }
    armed.pointee.end = end
  }

  /// Deletes the file: the run ended, and no try of it trapped.
  func finish() {
    try? Store.delete(file)
  }
}

extension Choice {
  /// Adds the choice to `text` as a file has it, and a space.
  fileprivate func write(to text: inout [UInt8]) {
    text.append(contentsOf: String(value).utf8)
    text.append(UInt8(ascii: "/"))
    text.append(contentsOf: String(bound).utf8)
    text.append(UInt8(ascii: " "))
  }
}

/// Asks the system to write no core dump should this process trap: a child runs a try that
/// trapped once, to trap again, and a dump would be left in the package it runs in, a file per
/// child, which makes mutastic run mutants one at a time.
func leaveNoCoreDump() {
  var none = rlimit(rlim_cur: 0, rlim_max: 0)
  #if canImport(Glibc)
    setrlimit(Int32(RLIMIT_CORE.rawValue), &none)
  #else
    setrlimit(RLIMIT_CORE, &none)
  #endif
}
