import Foundation

#if os(macOS) || os(Linux)
  #if canImport(Glibc)
    import Glibc
  #elseif canImport(Darwin)
    import Darwin
  #endif

  /// A child process's end, as the system has it, seen without reaping it. Foundation reaps the
  /// processes it starts, and says one ended only once its own source, on dispatch or a run loop,
  /// has run: with dispatch short of threads, or on Linux while a process the child left behind
  /// still holds what it was started with, it may say so late or never. Looked at here, an end is
  /// seen on the thread that looks, and the process is left for Foundation to reap.
  enum ChildEnd: Equatable {
    /// It exited, with this status.
    case exited(Int32)
    /// This signal ended it.
    case signalled(Int32)
    /// It has been reaped already, as by Foundation, so the system no longer says how it ended.
    case reaped

    /// How long between looks at whether a child has ended, in seconds.
    static let pause: TimeInterval = 0.005

    /// How the process `pid` ended, its end waiting to be reaped; `reaped` when a look fails, the
    /// process being no child of this one any more; nil while it runs. A look with `WNOHANG` never
    /// waits, so no signal interrupts it, and with `WNOWAIT` it leaves the end to be reaped.
    static func of(_ pid: pid_t) -> ChildEnd? {
      var info = siginfo_t()
      guard waitid(P_PID, id_t(pid), &info, WEXITED | WNOHANG | WNOWAIT) == 0 else {
        return .reaped
      }
      guard info.si_signo == SIGCHLD else { return nil }
      #if canImport(Glibc)
        let status = info._sifields._sigchld.si_status
      #else
        let status = info.si_status
      #endif
      // With `WEXITED` alone, a child either exited or was killed, with a core dumped or not.
      return Int(info.si_code) == Int(CLD_EXITED) ? .exited(status) : .signalled(status)
    }

    /// Whether the process `pid` has ended, reaped or not.
    static func seen(_ pid: pid_t) -> Bool { of(pid) != nil }

    /// How the process `pid` ended, if it did within about `seconds`, looked at every `pause` by
    /// `look`: the system's own look, but in tests.
    static func awaited(
      _ pid: pid_t, for seconds: TimeInterval, looking look: (pid_t) -> ChildEnd? = of
    ) -> ChildEnd? {
      for _ in 0..<Int(seconds / pause) {
        if let end = look(pid) { return end }
        Thread.sleep(forTimeInterval: pause)
      }
      return nil
    }

    /// How a process Foundation started ended, as Foundation heard it: `reason` and `status` are
    /// its `terminationReason` and `terminationStatus`.
    init(heard reason: Process.TerminationReason, status: Int32) {
      self = reason == .uncaughtSignal ? .signalled(status) : .exited(status)
    }

    /// This end, or, when it was reaped before it was seen, the end `heard` says, nil when it
    /// isn't heard.
    func known(else heard: () -> ChildEnd?) -> ChildEnd? {
      self == .reaped ? heard() : self
    }
  }
#endif
