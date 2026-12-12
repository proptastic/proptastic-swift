# SS4 spike: async steps on a controlled executor

Spike for the Swift edition plan (vault: `reports/Proptastic Swift edition plan.md`, section 3,
and Q6, decided by Brian on 12 Dec: threads first, async if this spike says it's honest). Not
proptastic's design: just enough code to see what an executor of proptastic's own can reach. Run
on the 5090 (Linux x86_64) in `swift:6.2-noble` (6.2.4), 12 Dec 2026:

```sh
docker run --rm -v "$PWD":/w -w /w swift:6.2-noble swift test
```

## How

`Controlled` is a `TaskExecutor` (SE-0417, Swift 6.0): `enqueue` only queues the job. Each step
starts as `Task(executorPreference: controlled) { await step() }`, and one thread proptastic owns
runs the queued jobs one at a time, `job.runSynchronously(on:)`, choosing the next from those
ready by the schedule's choices. With one job ready there's nothing to choose; with two or more,
that's a switch point.

## What it reaches

| Test | Result |
|---|---|
| Lost update: two steps each read a counter, `await Task.yield()`, then write | Both outcomes found in the 64 schedules of 6 choices: `2`, and the lost update `1` from `[0, 0, 0, 0, 0, 0]`. 3 to 5 switch points a schedule |
| The same losing choices again, 20 times | `1` every time: a schedule replays |
| An actor's `withdraw(60)` that checks the balance, suspends, then takes it, run twice on 100 | Balance `-20` (reentrancy: both passed the check) and `40` |
| A step that sleeps | Finishes: the timer's wakeup comes back to the executor |
| A step that awaits a detached task | Finishes, but the detached task ran outside the schedule |

Where a step's work runs:

| Inside a step | Runs on proptastic's executor |
|---|---|
| The step itself | Yes |
| `async let`, a task group's child | **Yes**: structured children inherit the preference |
| A default actor's methods | **Yes**: a default actor follows the task's executor preference (the reentrancy bug was found) |
| `Task { … }` | No |
| `Task.detached { … }` | No |
| `MainActor.run`, an actor with its own executor | No |

## What it means for the library

- **Async steps are honest within a boundary we can state:** the steps, their structured children
  and default actors are scheduled by proptastic and replay exactly; `Task {}`, detached tasks,
  the main actor, custom-executor actors and work that comes back from outside (timers, I/O) run
  outside the schedule. That's the same shape as Java's "code outside the switch points", and the
  docs and the pass line should say it the same way.
- **So Q6's condition holds:** async steps can be in the first release, beside threads, on
  `TaskExecutor` (macOS 15 and later on Apple platforms, which the 6.2 floor already implies for
  `Int128`).
- **A step that leaves the schedule** still finishes, but whatever it did off the executor isn't
  searched. To decide in SC2: whether proptastic warns when a step's job count doesn't add up, or
  only documents the boundary.
- **Timers make arrival order depend on time:** a sleeping step's job comes back later, so a
  schedule with sleeps may not replay exactly. Steps should use proptastic's own clock rather than
  `Task.sleep`, as Java's off-schedule replays do (board, "Off-schedule replays and users' timed
  calls").
- **The pass line counts switch points** as Java's does: here 3 to 5 a schedule.

## Left for the Mac

- The same on Apple's runtime (macOS 15 and later): default actors and the preference.
