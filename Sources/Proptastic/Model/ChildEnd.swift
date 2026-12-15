import Foundation

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

/// A child process's end, as the system has it, seen without reaping it. Foundation reaps the
/// processes it starts, and says one ended only once its own source, on dispatch or a run loop,
/// has run: with dispatch short of threads, it may never say so. Looked at here, an end is seen
/// on the thread that looks, and the process is left for Foundation to reap.
enum ChildEnd {
  /// How long between looks at whether a child has ended, in seconds.
  static let pause: TimeInterval = 0.005

  /// Whether the process `pid` has ended: its end waits to be reaped, or it has been reaped
  /// already, as a look that fails says, the process being no child of this one any more. A look
  /// with `WNOHANG` never waits, so no signal interrupts it.
  static func seen(_ pid: pid_t) -> Bool {
    var info = siginfo_t()
    guard waitid(P_PID, id_t(pid), &info, WEXITED | WNOHANG | WNOWAIT) == 0 else { return true }
    return info.si_signo == SIGCHLD
  }

  /// Whether the process `pid` ended within about `seconds`, looked at every `pause`.
  static func awaited(_ pid: pid_t, for seconds: TimeInterval) -> Bool {
    for _ in 0..<Int(seconds / pause) {
      if seen(pid) { return true }
      Thread.sleep(forTimeInterval: pause)
    }
    return false
  }
}
