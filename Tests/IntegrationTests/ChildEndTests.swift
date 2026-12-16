import Foundation
import Testing

@testable import Proptastic

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

/// `script` run by `/bin/sh` in a process started without Foundation, so nothing but the test
/// hears of its end or reaps it: its process id. It holds a copy of every descriptor the tests
/// have open, a model's pipes among them, so it's kept short, and what it runs is `exec`ed, so
/// killing it lets them go.
private func spawned(_ script: String) throws -> pid_t {
  var pid: pid_t = 0
  let words = ["/bin/sh", "-c", script]
  let arguments: [UnsafeMutablePointer<CChar>?] = words.map { word in strdup(word) } + [nil]
  defer { arguments.forEach { argument in free(argument) } }
  let environment: [UnsafeMutablePointer<CChar>?] = [nil]
  let started = posix_spawn(&pid, "/bin/sh", nil, nil, arguments, environment)
  guard started == 0 else { throw POSIXError(POSIXErrorCode(rawValue: started) ?? .EINVAL) }
  return pid
}

/// The exit status of the process `pid`, reaped.
private func reaped(_ pid: pid_t) -> Int32? {
  var status: Int32 = 0
  guard waitpid(pid, &status, 0) == pid else { return nil }
  return (status >> 8) & 0xff
}

/// The integration tier: each test starts a process.
@Suite struct ChildEndTests {
  /// A child's end that no callback reports is seen all the same, and left for its parent to
  /// reap.
  @Test func anEndNoOneHasHeardOfIsSeenAndLeftToReap() throws {
    let pid = try spawned("exit 3")
    #expect(ChildEnd.awaited(pid, for: 10) == .exited(3))
    #expect(ChildEnd.seen(pid))
    #expect(ChildEnd.of(pid) == .exited(3))
    #expect(reaped(pid) == 3)
  }

  @Test func aChildASignalEndedIsSeenEndedByIt() throws {
    let pid = try spawned("kill -KILL $$")
    #expect(ChildEnd.awaited(pid, for: 10) == .signalled(SIGKILL))
    #expect(reaped(pid) != nil)
  }

  @Test func aChildThatsReapedIsSeenToHaveEnded() throws {
    let pid = try spawned("exit 0")
    #expect(reaped(pid) == 0)
    #expect(ChildEnd.seen(pid))
    #expect(ChildEnd.of(pid) == .reaped)
  }

  @Test func aChildStillRunningIsntSeenToHaveEnded() throws {
    let pid = try spawned("exec sleep 30")
    #expect(!ChildEnd.seen(pid))
    #expect(ChildEnd.of(pid) == nil)
    let start = Date()
    #expect(ChildEnd.awaited(pid, for: 0.2) == nil)
    #expect(Date().timeIntervalSince(start) >= 0.2)
    kill(pid, SIGKILL)
    #expect(reaped(pid) != nil)
  }
}
