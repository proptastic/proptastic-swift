- **`lock(name)` and deadlocks on threads.** `lock("account")` is a `ProptasticSync.Mutex`, which
  reads as `Synchronization.Mutex`, with `withLock` and `withLockIfAvailable`; off a schedule it's
  a plain lock. On threads, taking it is a point where another thread may go on, a thread asking
  for it while another holds it waits, and a schedule where no thread can go on fails as a
  deadlock, `deadlock: thread 1 holds "London", waits for "Paris"; thread 2 holds "Paris", waits
  for "London"`, keyed on being one. `shrunk steps:` shows under each step the locks it took
  (`locks`), let go (`unlocks`) or waited for (`waits for`), one taken and let go at once on one
  line, `locks and unlocks "count"`, and where it paused, `paused before it takes "Paris"`. As
  Swift can't unwind a thread, the threads in a step when a schedule ends another way finish it
  one at a time, every lock theirs, and go back for the next; only a stuck thread, and those in a
  step with it, are left. The stuck message says to take locks from `ProptasticSync`.
