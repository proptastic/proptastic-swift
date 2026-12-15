@_spi(Points) import ProptasticSync

/// What a schedule did: the steps the threads took, its events, the state they left, how it ended
/// if not with every thread done, and the first steps it took, by their place among those drawn.
struct Scheduled<S> {
  var calls: [Call] = []
  var events: [Move] = []
  let state: S
  var ended: Ended?
  var first: [Int] = []
}

extension Steps where S: AnyObject & Sendable {
  /// Runs `run` on the schedule `explorer` picks: the first steps on this thread, then the
  /// threads', each on a thread of proptastic's own from `pool`. What it did, and the explorer back
  /// for the next schedule.
  func scheduled(_ run: Threaded<S>, _ explorer: Explorer, pool: Hands = .shared)
    -> (Scheduled<S>, Explorer)
  {
    var scheduled = takenFirst(run)
    guard scheduled.ended == nil else { return (scheduled, explorer) }
    let shared = Shared(Control(threads: run.threads.count, explorer: explorer))
    let taking = pool.hands(run.threads.count)
    let state = scheduled.state
    for (thread, hand) in taking.enumerated() {
      let jobs = run.threads[thread].map { drawn in Job { took(drawn, on: state) } }
      let worker = Worker(shared: shared, thread: thread, hand: hand)
      hand.give { Scheduling.$points.withValue(worker) { worker.takeAll(jobs) } }
    }
    shared.locked { control in control.decide(from: nil) }
    shared.awaited(Stuck.after)
    // Taken while the schedule is held, so a stuck thread that comes back later changes nothing.
    let control = shared.locked { control in control }
    pool.kept(taking, left: control.leftBehind)
    scheduled.calls = control.calls
    scheduled.events = control.events
    scheduled.ended = control.ended
    return (scheduled, control.explorer)
  }

  /// Runs `run`, whose steps await, on the schedule `explorer` picks: the first steps on this
  /// thread, waiting for each, then each thread's in a task of its own, every task's jobs run one
  /// at a time on a thread of proptastic's own from `pool` (S13). What it did, and the explorer
  /// back for the next schedule.
  func scheduledOnTasks(_ run: Threaded<S>, _ explorer: Explorer, pool: Hands = .shared)
    -> (Scheduled<S>, Explorer)
  {
    var scheduled = takenFirst(run)
    guard scheduled.ended == nil else { return (scheduled, explorer) }
    let lanes = Lanes(Control(threads: run.threads.count, explorer: explorer))
    let state = scheduled.state
    for (thread, lane) in lanes.lanes.enumerated() {
      let jobs = run.threads[thread].map { drawn in AwaitedJob { await awaited(drawn, on: state) } }
      let worker = TaskWorker(shared: lanes.shared, thread: thread)
      Task(executorPreference: lane) { await worker.takeAll(jobs) }
    }
    let runner = pool.hands(1)
    runner[0].run { lanes.drive() }
    lanes.shared.awaited(Stuck.after) { control, wait in control.stall(after: wait) }
    let control = lanes.shared.locked { control in control }
    pool.kept(runner, left: control.left ? [0] : [])
    scheduled.calls = control.calls
    scheduled.events = control.events
    scheduled.ended = control.ended
    return (scheduled, control.explorer)
  }

  /// A new state with the first steps of `run` taken on it, one at a time on this thread with no
  /// point between, each invariant checked after each taken; how the schedule ended if one failed
  /// or broke an invariant.
  private func takenFirst(_ run: Threaded<S>) -> Scheduled<S> {
    var scheduled = Scheduled(state: start())
    for (index, drawn) in run.first.enumerated() {
      let took = took(drawn, on: scheduled.state)
      guard took != .skipped else { continue }
      scheduled.first.append(index)
      let number = scheduled.first.count
      if case .failed(let fault) = took {
        scheduled.ended = .firstFailed(number: number, fault: fault)
        break
      }
      if let broken = invariants.firstIndex(where: { invariant in !invariant.holds(scheduled.state)
      }) {
        scheduled.ended = .firstBroke(number: number, invariant: broken)
        break
      }
    }
    return scheduled
  }
}
