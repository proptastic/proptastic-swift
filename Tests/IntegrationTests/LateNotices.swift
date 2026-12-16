import Foundation
import Testing

@testable import Proptastic

/// An `sh` script that ends at once, leaving behind a process of its own that runs while `flag`
/// is there, 20 seconds at most, and ignores SIGTERM, as stopping a model sends it: what it holds
/// open of its parent's, as Foundation's way of hearing of its parent's end on Linux, stays open
/// as long.
func leavingBehind(_ flag: URL) -> String {
  """
  trap '' TERM
  touch "\(flag.path)"
  i=0
  while [ -e "\(flag.path)" ] && [ $i -lt 200 ]; do sleep 0.1; i=$((i + 1)); done \
    < /dev/null > /dev/null 2>&1 &
  """
}

/// Whether Foundation hears within `seconds` that a process it started, `script` in `sh`, has
/// ended, once its end is seen without Foundation.
func foundationHears(_ script: String, within seconds: TimeInterval) throws -> Bool {
  let probe = Process()
  probe.executableURL = URL(fileURLWithPath: "/bin/sh")
  probe.arguments = ["-c", script]
  try probe.run()
  _ = try #require(ChildEnd.awaited(probe.processIdentifier, for: 10))
  let deadline = Date(timeIntervalSinceNow: seconds)
  while probe.isRunning && Date() < deadline { usleep(10_000) }
  return !probe.isRunning
}
