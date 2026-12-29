import Foundation
import Testing

@testable import Proptastic

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

@Suite struct WatchTests {
  @Test func eachTryIsWrittenOverTheLastAndArmedOnlyWhileItRuns() throws {
    let file = scratch().appendingPathComponent("running/test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: "crashed\n"))
    var during: [String?] = []
    var armed: [UnsafeMutableRawPointer?] = []
    watch.around(.choices(try choices("1/9 0/1 3/9"))) {}
    watch.around(.example(2)) {
      during.append(contents(file))
      armed.append(pthread_getspecific(Signals.slot))
    }
    #expect(during == ["at=A.swift:1\nexample=2\n"])
    #expect(armed.only.flatMap { $0 } != nil)
    #expect(pthread_getspecific(Signals.slot) == nil)
    // Once it has run it isn't the last armed: another try may be since, but never this one.
    #expect(Signals.last.armed != armed.only.flatMap { $0 })
    #expect(contents(file) == "at=A.swift:1\nexample=2\n")
  }

  @Test func aTryThatGoesOnIsWrittenOverAsItRuns() throws {
    let file = scratch().appendingPathComponent("test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: "crashed\n"))
    var (during, ends) = ([String?](), [off_t?]())
    func goesOn(_ drawn: String, _ next: String) throws {
      watch.goesOn(try choices(drawn).choices, try choices(next).choices)
      during.append(contents(file))
      ends.append(
        pthread_getspecific(Signals.slot)?.assumingMemoryBound(to: Armed.self).pointee.end)
    }
    for _ in 0..<2 {
      var thrown: (any Error)?
      watch.around(.choices(try choices("1/1 0/999"))) {
        do {
          try goesOn("1/1 0/9", "1/1 123/456")
          try goesOn("1/1 0/9 1/1 7/9", "1/1")
          try goesOn("1/1 0/9 1/1 7/9 1/1 2/3", "1/1 4/5")
        } catch { thrown = error }
      }
      #expect(thrown == nil)
    }
    let said = [
      "1/1 0/9 1/1 123/456", "1/1 0/9 1/1 7/9 1/1", "1/1 0/9 1/1 7/9 1/1 2/3 1/1 4/5",
    ].map { choices in "at=A.swift:1\nchoices=\(choices)\n" }
    #expect(during == said + said)
    #expect(ends == (said + said).map { text in off_t(text.utf8.count) })
  }

  @Test func theFileIsCutOnlyWhereATextIsShorter() throws {
    let file = scratch().appendingPathComponent("test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: ""))
    let cuts = [12, 7, 7, 345, 6].map { number in
      watch.around(.example(number)) {}
      return watch.cuts
    }
    #expect(cuts == [0, 1, 1, 1, 2])
    #expect(contents(file) == "at=A.swift:1\nexample=6\n")
  }

  @Test func whatTheHandlerReadsSaysTheMessageAndWhereCrashedGoes() throws {
    let file = scratch().appendingPathComponent("test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: "proptastic: it\n"))
    var armed: Armed?
    watch.around(.example(12)) {
      armed = pthread_getspecific(Signals.slot)?.assumingMemoryBound(to: Armed.self).pointee
    }
    let read = try #require(armed)
    let said = String(
      bytes: UnsafeBufferPointer(start: read.message, count: read.count), encoding: .utf8)
    #expect(said == "proptastic: it\n")
    #expect(read.end == "at=A.swift:1\nexample=12\n".utf8.count)
    let marked = pwrite(read.file, Running.crashedLine, Running.crashedLine.utf8.count, read.end)
    #expect(marked == Running.crashedLine.utf8.count)
    #expect(contents(file) == "at=A.swift:1\nexample=12\ncrashed\n")
  }

  @Test func aFinishedRunsFileGoes() throws {
    let file = scratch().appendingPathComponent("running/test.txt")
    let watch = try #require(Watch(file: file, at: "A.swift:1", message: ""))
    #expect(FileManager.default.fileExists(atPath: file.path))
    watch.finish()
    #expect(!FileManager.default.fileExists(atPath: file.path))
  }

  @Test func aFileThatCantBeOpenedIsNoWatch() throws {
    let folder = scratch()
    try written("a file, not a folder", to: folder.appendingPathComponent("running"))
    #expect(
      Watch(file: folder.appendingPathComponent("running/test.txt"), at: "", message: "") == nil)
  }

  @Test(arguments: [
    (Int32(0), false), (-6, false), (1, true), (0x80, true), (0xFFFF, true), (0x10000, false),
    (0x10001, false),
  ])
  func aFaultsCodeIsFrom1AndASignalSentsIsNot(code: Int32, fault: Bool) {
    var info = siginfo_t()
    info.si_code = code
    #expect(Signals.isFault(&info, nil) == fault)
    #expect(!Signals.isFault(nil, nil))
    #expect(Signals.isFault(code: code, instruction: nil) == fault)
  }

  /// `brk #0`, `brk #1` and `brk #0xf000`, Swift's trap; `svc #0x80`, where a raise stops; `nop`.
  @Test(arguments: [
    (UInt32(0xD420_0000), true), (0xD420_0020, true), (0xD43E_0000, true), (0xD400_1001, false),
    (0xD503_201F, false), (0xD440_0000, false), (0xD420_0001, false), (0xD460_0000, false),
  ])
  func aBreakpointIsAFaultWhateverItsCode(instruction: UInt32, breakpoint: Bool) {
    #expect(Signals.isBreakpoint(instruction) == breakpoint)
    #expect(Signals.isFault(code: 0, instruction: instruction) == breakpoint)
    #expect(Signals.isFault(code: 1, instruction: instruction))
  }

  @Test func aSignalIsTheThreadsTryOrForOneSentItselfTheLastArmed() {
    let thread = UnsafeMutableRawPointer(bitPattern: 0x10)
    let last = UnsafeMutableRawPointer(bitPattern: 0x20)
    #expect(Signals.owner(thread: thread, sentItself: true, last: last) == thread)
    #expect(Signals.owner(thread: thread, sentItself: false, last: last) == thread)
    #expect(Signals.owner(thread: nil, sentItself: true, last: last) == last)
    #expect(Signals.owner(thread: nil, sentItself: false, last: last) == nil)
  }

  @Test func aSignalSentItselfIsNoFaultFromThisProcess() {
    #expect(Signals.sentItself(fault: false, sender: 7, me: 7))
    #expect(!Signals.sentItself(fault: true, sender: 7, me: 7))
    #expect(!Signals.sentItself(fault: false, sender: 8, me: 7))
    #expect(!Signals.sentItself(fault: false, sender: nil, me: 7))
  }

  @Test func aSignalsSenderIsTheProcessItsDetailsName() {
    var info = siginfo_t()
    #if canImport(Glibc)
      info._sifields._kill.si_pid = 42
    #else
      info.si_pid = 42
    #endif
    #expect(Signals.sender(of: &info) == 42)
    #expect(Signals.sender(of: nil) == nil)
  }

  @Test func theLastArmedIsNoneOnceItRanUnlessAnotherWasArmedSince() throws {
    let tries = LastArmed()
    let first = try #require(UnsafeMutableRawPointer(bitPattern: 0x10))
    let second = try #require(UnsafeMutableRawPointer(bitPattern: 0x20))
    #expect(tries.armed == nil)
    tries.arm(first)
    #expect(tries.armed == first)
    tries.arm(second)
    tries.disarm(first)
    #expect(tries.armed == second)
    tries.disarm(second)
    #expect(tries.armed == nil)
  }

  @Test func theHandlerIsInstalledForEachTrapsSignalOnce() {
    _ = Signals.installed
    for signal in Signals.caught {
      var action = sigaction()
      sigaction(signal, nil, &action)
      #expect(action.sa_flags & SA_SIGINFO != 0)
      #expect(action.sa_flags & SA_ONSTACK != 0)
    }
  }
}
