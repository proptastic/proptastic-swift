- **Checks run on a bounded crowd of threads.** Each check runs on a thread of proptastic's own,
  and with nothing to bound them, a test run's every check started at once, a thread each and
  more for steps on threads, and the threads were kept for good: hundreds in one process, enough
  on macOS to starve the system's own of threads, so a sleeping step's wake came late or never.
  As many checks run at once as the machine has cores, at least 4, the rest waiting, suspended,
  and at most twice as many idle threads are kept.
