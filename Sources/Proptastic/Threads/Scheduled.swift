@_spi(Points) import ProptasticSync

/// What a schedule did: the steps the threads took, its events, the state they left, how it ended
/// if not with every thread done, and the first steps it took, by their place among those drawn.
struct Scheduled<S> {
  var calls: [Call] = []
  var events: [Move] = []
  let state: S
  /// The handles its steps kept: the first steps', which the threads' steps draw.
  let pool: Pool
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
    let (state, handles) = (scheduled.state, scheduled.pool)
    for (thread, hand) in taking.enumerated() {
      let jobs = run.threads[thread].map { drawn in Job { took(drawn, on: state, in: handles) } }
      let worker = Worker(shared: shared, thread: thread, hand: hand)
      hand.give { Scheduling.$points.withValue(worker) { worker.takeAll(jobs) } }
    }
    Search.Watched.process.untimed {
      shared.locked { control in control.decide(from: nil) }
      shared.awaited(Stuck.after)
    }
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
    let (state, handles) = (scheduled.state, scheduled.pool)
    for (thread, lane) in lanes.lanes.enumerated() {
      let jobs = run.threads[thread].map { drawn in
        AwaitedJob { await awaited(drawn, on: state, in: handles) }
      }
      let worker = TaskWorker(shared: lanes.shared, thread: thread)
      Task(executorPreference: lane) { await worker.takeAll(jobs) }
    }
    let runner = pool.hands(1)
    Search.Watched.process.untimed {
      runner[0].run { lanes.drive() }
      lanes.shared.awaited(Stuck.after) { control, wait in control.stall(after: wait) }
    }
    let control = lanes.shared.locked { control in control }
    pool.kept(runner, left: control.left ? [0] : [])
    scheduled.calls = control.calls
    scheduled.events = control.events
    scheduled.ended = control.ended
    return (scheduled, control.explorer)
  }

  /// A new state with the first steps of `run` taken on it, one at a time on this thread with no
  /// point between, each invariant checked after each taken; how the schedule ended if one failed
  /// or broke an invariant. A run still to be drawn is drawn here, each first step taken as it's
  /// drawn and each step drawn on the state and the handles the first steps before it left, so
  /// each step of a try is taken once on its first schedule (decisions 109 and 167).
  private func takenFirst(_ run: Threaded<S>) -> Scheduled<S> {
    var scheduled = Scheduled<S>(state: start(), pool: Pool())
    if let source = run.lent {
      drawnTaking(run, from: source, &scheduled)
    } else {
      for (index, drawn) in run.first.enumerated() where scheduled.ended == nil {
        taken(index, drawn, &scheduled)
      }
    }
    return scheduled
  }

  /// Draws `run` from `source`, taking each first step as it's drawn until one ends the schedule.
  private func drawnTaking(_ run: Threaded<S>, from source: Source, _ scheduled: inout Scheduled<S>)
  {
    _ = source.open(.draw)
    _ = source.open(.steps)
    source.startSwarm()
    var parts = RunParts<S>(count: run.threads.count)
    var drawing: Drew<S>
    repeat {
      drawing = parts.drawn(
        self, from: source, on: StepDrawing(state: scheduled.state, pool: scheduled.pool))
      if case .kept(let drawn, 0) = drawing, scheduled.ended == nil {
        taken(parts.parts[0].count - 1, drawn, &scheduled)
      }
    } while !drawing.stopped
    run.drawn(parts)
  }

  /// Takes the first step `drawn`, at `index` among the first steps, on the schedule's state;
  /// skipped, it's no step taken; failed, or breaking an invariant, it ends the schedule.
  private func taken(_ index: Int, _ drawn: DrawnStep<S>, _ scheduled: inout Scheduled<S>) {
    let took = took(drawn, on: scheduled.state, in: scheduled.pool)
    guard took != .skipped else { return }
    scheduled.first.append(index)
    let number = scheduled.first.count
    if case .failed(let fault) = took {
      scheduled.ended = .firstFailed(number: number, fault: fault)
    } else if let broken = invariants.firstIndex(where: { invariant in
      !invariant.holds(scheduled.state)
    }) {
      scheduled.ended = .firstBroke(number: number, invariant: broken)
    }
  }
}
