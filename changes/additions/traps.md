- **A try that traps is named, then shrunk in child processes.** An index out of range, a force
  unwrap of `nil` or a failed `precondition` ends the test process, as Swift can't unwind it:
  proptastic now says which property crashed, its seed and the line to run it again, before Swift's
  own crash report. The next run of that test replays the crashing try in child processes, each the
  test binary run for that one test, shrinks it there to the smallest input that traps at the same
  place, and reports it as any failure, saying how many child processes it took. Tests running
  beside the crash don't finish, and aren't replayed. `PROPTASTIC_REPLAY=false` turns it off.
