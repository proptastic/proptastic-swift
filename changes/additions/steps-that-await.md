- **Steps that await, and on threads, steps on tasks.** `.step(name, …) { state, … in await … }`
  takes a step that suspends, at every arity. One at a time it runs on a thread of proptastic's
  own while the run waits for it. Under `.threads(n)`, each thread's steps run in a task of their
  own, and one thread of proptastic's runs every task's jobs one at a time, the schedule picking
  which at each, so every suspension is a point (S13): an update lost across an `await`, and a
  default actor's reentrancy, are found, and a schedule replays exactly. A step's `async let`s,
  its task groups' children and the default actors it calls are scheduled with it; a
  `Task { … }`, a detached task, the main actor and an actor with an executor of its own run
  outside the schedule, and a sleep comes back by a timer, which a schedule may not replay. Every
  thread's task runs on one thread of proptastic's, so `Thread.current` is the same in each, and
  no lock is a point there: a job that blocks, as on a lock another task holds across an
  `await`, fails as stuck, saying to wait with `await`. A stateful check now waits for its
  threads and its steps on a thread of proptastic's own, never one of Swift's cooperative pool,
  so checks run together and a sleeping step's wake always finds a thread. Tasks that wait for
  what nothing scheduled gives fail after 10 seconds, `no thread's task went on in 10 seconds`,
  and are left waiting.
