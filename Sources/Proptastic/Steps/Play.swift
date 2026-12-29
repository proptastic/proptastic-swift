/// What a stateful test's run throws when it fails: the failure, its steps with it, which an
/// error's text alone couldn't carry.
struct Traced: Error {
  let fault: Fault
}

extension Steps {
  /// Takes `script`'s steps on a new state, checking every invariant at the start and after each
  /// step taken, and drawing each as the run reaches it where the steps draw as the run goes. A
  /// step whose precondition doesn't hold, that `assume` skips, or whose handle isn't live, isn't
  /// taken. The run keeps its own handles, so a step's handles are its own run's values. The first
  /// invariant to break, or step to fail, ends the run, throwing its `Traced` failure: the check
  /// of a stateful test's property.
  func play(_ script: Script<S>) throws {
    let upcoming = Upcoming(script, of: self)
    do { try play(upcoming) } catch {
      upcoming.failed()
      throw error
    }
  }

  private func play(_ upcoming: Upcoming<S>) throws {
    var state = start()
    let pool = Pool()
    var taken: [TakenStep] = []
    try watched(state, after: taken) { (watching) throws(Left) in try watching.start(state) }
    try holding(state, after: taken)
    while let reached = try upcoming.next(on: state, pool) {
      guard case .step(let drawn) = reached,
        let kept = try took(drawn, on: &state, pool, after: taken)
      else {
        upcoming.stepped(state)
        continue
      }
      taken.append(drawn.keeping(kept))
      try watched(state, after: taken) { (watching) throws(Left) in
        try watching.step(state, taken, drawn)
      }
      try holding(state, after: taken)
      upcoming.stepped(state)
    }
    try watched(state, after: taken) { (watching) throws(Left) in try watching.end() }
    ending?(state, taken)
  }

  /// Takes `drawn` on `state`, with `pool` the task's: the handles it kept, or nil when it wasn't
  /// taken, as one `assume` skipped, or whose handle isn't live, wasn't. Its own failure, an issue
  /// it recorded or else an error it threw, ends the run.
  private func took(
    _ drawn: DrawnStep<S>, on state: inout S, _ pool: Pool, after taken: [TakenStep]
  ) throws -> [KeptHandle]? {
    let tried = Tried.current
    let before = tried.recorded
    let (kept, thrown) = pool.taking { try drawn.take(&state) }
    guard var own = tried.fault(since: before) ?? thrown.flatMap(threw) else {
      return thrown == nil ? kept : nil
    }
    var ending = StepEnding.failed
    if case .thrown = own.kind { ending = .threw }
    own.trace = Trace(
      taken: (taken + [drawn.keeping(kept)]).map(\.said), state: stateText(state), ending: ending)
    throw Traced(fault: own)
  }

  /// What `check` says of the run so far, `taken` reaching `state`, from what watches the steps, as
  /// a spec they follow does: when the run left it, the run ends, its failure keyed on the spec.
  private func watched(
    _ state: S, after taken: [TakenStep], _ check: (Watching<S>) throws(Left) -> Void
  ) throws {
    guard let watching else { return }
    do throws(Left) {
      try check(watching)
    } catch {
      let ending = StepEnding.spec(key: error.key, more: error.more)
      let through = error.through ?? Left.Through(taken: taken.map(\.said), state: stateText(state))
      let trace = Trace(taken: through.taken, state: through.state, ending: ending)
      throw Traced(fault: Fault(message: error.message, kind: .issue(at: nil), trace: trace))
    }
  }

  /// Each invariant, after `taken`: the first that doesn't hold ends the run.
  private func holding(_ state: S, after taken: [TakenStep]) throws {
    guard let broken = invariants.first(where: { invariant in !invariant.holds(state) }) else {
      return
    }
    let said = taken.map(\.said)
    let trace = Trace(taken: said, state: stateText(state), ending: .broke(broken.name))
    throw Traced(
      fault: Fault(
        message: Proptastic.broke(broken.name, after: said), kind: .issue(at: nil), trace: trace))
  }
}

/// What a run's play reaches next: a step to take, or one skipped as its precondition doesn't
/// hold.
enum Reached<S> {
  case step(DrawnStep<S>)
  case skipped
}

/// A run's steps as its play reaches them: drawn already, in order, or drawn from the try's
/// source as the play reaches each, on the state and the handles the steps before it left
/// (decision 167). Those it draws are spanned as steps drawn ahead are: the draw, the steps, and
/// each step its flag, its pick and its arguments; the draw's and the steps' spans are left open,
/// so they end where the run's choices do.
private final class Upcoming<S> {
  private let script: Script<S>
  private let steps: Steps<S>
  private let asItGoes: Bool
  /// The next of the steps drawn ahead.
  private var place = 0
  /// Where the last step drawn from the lent source began, past its flag.
  private var from = 0

  init(_ script: Script<S>, of steps: Steps<S>) {
    self.script = script
    self.steps = steps
    asItGoes = steps.asItGoes
    _ = script.lent?.open(.draw)
    _ = script.lent?.open(.steps)
    script.lent?.startSwarm()
  }

  /// The next step, on `state` and the handles in `pool`: nil once the run's steps are done.
  func next(on state: S, _ pool: Pool) throws -> Reached<S>? {
    guard let source = script.lent else { return ahead(on: state) }
    let reached = drawn(from: source, on: StepDrawing(state: state, pool: pool))
    // A draw that found nothing it keeps ends the run there.
    guard source.rejected == nil else { throw Discarded.error }
    return reached
  }

  /// Tells a search over every state that the step the run drew last left it at `state`: one that
  /// follows the run may have it draw one more.
  func stepped(_ state: S) {
    guard let source = script.lent else { return }
    steps.stepping?(state, source, from)
  }

  /// The run failed. Steps drawn ahead have read the flag that says stop before one fails, so those
  /// drawn as they go only to be followed do too: the same choices, for the counterexample. Where a
  /// draw was refused instead, what the run took ended there, whatever is drawn after.
  func failed() {
    guard let source = script.lent, !asItGoes, script.played < mostSteps else { return }
    _ = source.flag(another)
  }

  /// The next step drawn ahead, skipped when its precondition doesn't hold of `state`.
  private func ahead(on state: S) -> Reached<S>? {
    guard place < script.steps.count else { return nil }
    let drawn = script.steps[place]
    place += 1
    return steps.kinds[drawn.kind].allows(state) ? .step(drawn) : .skipped
  }

  /// The next step drawn from `source` after the flag that says another, its precondition checked
  /// once it's picked, before its arguments: none once the flag says stop, or 50 are drawn.
  private func drawn(from source: Source, on drawing: StepDrawing<S>) -> Reached<S>? {
    let flag = source.mark
    guard script.played < mostSteps, source.flag(another) else { return nil }
    script.played += 1
    let span = source.open(.step, from: flag)
    defer { source.close(span) }
    from = source.mark
    let kind = steps.kinds[source.step(of: steps.kinds.count)]
    guard asItGoes else {
      let drawn = kind.drawn(from: source, nil)
      return kind.allows(drawing.state) ? .step(drawn) : .skipped
    }
    guard kind.allows(drawing.state) else { return .skipped }
    return .step(kind.drawn(from: source, drawing))
  }
}

/// A step's error as its own failure, `threw`: named by the error's type and its `description`
/// (the `threw` binding, E11); nil for `assume`'s, which skips the step, as a handle that isn't
/// live does; and a step's mistake, handles of another type or a domain from the state with no
/// values, as the failure it says.
func threw(_ error: any Error) -> Fault? {
  switch error {
  case is Discarded, is NotLive: return nil
  case let mistake as HandleTypes: return Fault(message: mistake.message, kind: .issue(at: nil))
  case let empty as Empty: return Fault(message: empty.reason, kind: .issue(at: nil))
  default:
    let type = type(of: error)
    return Fault(message: "\(type): \(error)", kind: .thrown(type: String(reflecting: type)))
  }
}
