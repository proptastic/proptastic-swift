- **Steps on threads: `forAll(steps).threads(n)`, `thread([…])` and `first([…])`.** On steps over
  a state that's a `Sendable` class, `.threads(n)`, 1 to 8, draws some steps to take first, on one
  thread, then each thread's, 2 on average and at most 5 each, and runs them on every schedule
  with at most 2 preemptions, fewest first, up to 1,000 a try: only one thread runs at a time, on
  threads of proptastic's own, switching only before each step but a thread's first. A schedule
  fails on a thread that doesn't come back in 10 seconds, named and left running; on a step's
  own failure, `step 2 of thread 2 failed: withdraw(60)`; and on an invariant broken after the
  threads' steps or the first steps. A failure shows `shrunk steps:` as a column per thread, time
  going down, how each step ended under it (`→ threw …`, `→ skipped`), and pins
  `.example(first([…]), thread([…]), thread([…]))`, which runs on every schedule too. Shrinking
  keeps the failure it was given: a stuck thread, a broken invariant by its name, or a step's own.
