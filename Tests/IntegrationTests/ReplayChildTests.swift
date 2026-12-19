import Foundation
import Testing

@testable import Proptastic

#if os(macOS) || os(Linux)
  /// A child replaying a crash, `script` in `sh`, that may run `limit` seconds.
  private func child(_ script: String, limit: TimeInterval = 120) -> Child {
    var child = Child(
      executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", script], environment: [:])
    child.limit = limit
    return child
  }

  /// What a child that traps at `place` writes before it does, and its trap.
  private func traps(at place: String) -> String {
    "echo '\(place): Fatal error' >&2; kill -ILL $$"
  }

  /// The integration tier: each test starts a child process.
  @Suite struct ReplayChildTests {
    /// The stuck replay this guards against: a child that had trapped, while Foundation hadn't
    /// heard it had ended, was stopped at its limit and its crash went unshrunk. On Linux,
    /// Foundation hears of a child's end once every process holding what the child was started
    /// with has let go, so a child leaving a process behind has ended long before Foundation
    /// hears; on a Mac it hears at once, so there this proves nothing, and says so as a known
    /// issue.
    @Test func aChildThatTrappedIsHeardThoughFoundationHasntHeard() throws {
      let folder = scratch()
      let probeFlag = folder.appendingPathComponent("probe")
      let childFlag = folder.appendingPathComponent("child")
      defer {
        try? FileManager.default.removeItem(at: probeFlag)
        try? FileManager.default.removeItem(at: childFlag)
      }
      if try foundationHears(leavingBehind(probeFlag), within: 1) {
        withKnownIssue("Foundation heard at once that a process leaving one behind ended") {
          Issue.record("this platform's Foundation can't be kept from hearing: nothing is tested")
        }
      }
      let leaving = child(leavingBehind(childFlag) + "\n" + traps(at: "A.swift:3"), limit: 10)
      let start = Date()
      #expect(
        leaving.trapped()
          == Fault(message: "A.swift:3: Fatal error", kind: .trapped(at: "A.swift:3"))
      )
      #expect(Date().timeIntervalSince(start) < 5)
    }

    /// Foundation may reap a child before it's seen to have ended: how it ended is then what
    /// Foundation heard.
    @Test func aChildReapedBeforeItsSeenIsAsFoundationHeard() {
      var trapping = child(traps(at: "A.swift:4"))
      trapping.look = { _ in .reaped }
      #expect(
        trapping.trapped()
          == Fault(message: "A.swift:4: Fatal error", kind: .trapped(at: "A.swift:4"))
      )
      var exiting = child("echo 'A.swift:5: Fatal error' >&2; exit 0")
      exiting.look = { _ in .reaped }
      #expect(exiting.trapped() == nil)
    }

    @Test func aChildReapedThatFoundationNeverHearsOfIsStoppedAtItsLimit() {
      var running = child("exec sleep 30", limit: 1)
      running.look = { _ in .reaped }
      let start = Date()
      #expect(running.trapped()?.kind == Children.overTime)
      #expect(Date().timeIntervalSince(start) >= 1)
    }

    /// Seen without Foundation, a child's end says how it ended: by a signal, which is a trap, or
    /// by exiting, which isn't, whatever it wrote.
    @Test func aChildSeenToHaveEndedIsAsTheSystemSays() {
      #expect(child(traps(at: "A.swift:6")).trapped()?.kind == .trapped(at: "A.swift:6"))
      #expect(child("echo 'A.swift:7: Fatal error' >&2; exit 1").trapped() == nil)
    }
  }
#endif
