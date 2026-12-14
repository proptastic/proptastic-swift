- **A check waits on a thread of proptastic's own, never one of Swift's cooperative pool.** A try's
  code may block the thread it's on, as a model's process, a crash's replay in a child process and
  a stateful check waiting for its threads do; on a thread of the pool, which is only as wide as
  the machine has cores, a few checks at once left other tasks, a sleeping step among them, no
  thread to go on with. Every check now runs on a thread of proptastic's own, the test's task
  suspended, so checks that block run together beside any other async work.
