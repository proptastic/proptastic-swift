/// What a stateful test's run throws when it fails: the failure, its steps with it, which an
/// error's text alone couldn't carry.
struct Traced: Error {
  let fault: Fault
}

extension Steps {
  /// Takes `script`'s steps on a new state, checking every invariant at the start and after each
  /// step taken. A step whose precondition doesn't hold, or that `assume` skips, isn't taken. The
  /// first invariant to break, or step to fail, ends the run, throwing its `Traced` failure: the
  /// check of a stateful test's property.
  func play(_ script: Script<S>) throws {
    var state = start()
    var taken: [Said] = []
    try holding(state, after: taken)
    for drawn in script.steps where kinds[drawn.kind].allows(state) {
      guard try took(drawn, on: &state, after: taken) else { continue }
      taken.append(drawn.said)
      try holding(state, after: taken)
    }
  }

  /// Takes `drawn` on `state`: whether it was taken, as one `assume` skipped wasn't. Its own
  /// failure, an issue it recorded or else an error it threw, ends the run.
  private func took(_ drawn: DrawnStep<S>, on state: inout S, after taken: [Said]) throws -> Bool {
    let tried = Tried.current
    let before = tried.recorded
    var thrown: (any Error)?
    do { try drawn.take(&state) } catch { thrown = error }
    guard var own = tried.fault(since: before) ?? thrown.flatMap(threw) else {
      return thrown == nil
    }
    var ending = StepEnding.failed
    if case .thrown = own.kind { ending = .threw }
    own.trace = Trace(taken: taken + [drawn.said], state: stateText(state), ending: ending)
    throw Traced(fault: own)
  }

  /// Each invariant, after `taken`: the first that doesn't hold ends the run.
  private func holding(_ state: S, after taken: [Said]) throws {
    guard let broken = invariants.first(where: { invariant in !invariant.holds(state) }) else {
      return
    }
    let trace = Trace(taken: taken, state: stateText(state), ending: .broke(broken.name))
    throw Traced(
      fault: Fault(
        message: Proptastic.broke(broken.name, after: taken), kind: .issue(at: nil), trace: trace))
  }
}

/// A step's error as its own failure, `threw`: named by the error's type and its `description`
/// (the `threw` binding, E11); nil for `assume`'s, which skips the step.
func threw(_ error: any Error) -> Fault? {
  guard !(error is Discarded) else { return nil }
  let type = type(of: error)
  return Fault(message: "\(type): \(error)", kind: .thrown(type: String(reflecting: type)))
}
