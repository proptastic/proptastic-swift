import Testing

/// Starts a stateful test of `steps`: `forAll(purse).check()`, with `.tries`, `.seed` and
/// `.example` as on any property.
public func forAll<S>(
  _ steps: Steps<S>, fileID: String = #fileID, filePath: String = #filePath, line: Int = #line
) -> StatefulProperty<S> {
  var property = Property<Script<S>>(refusal: nil) { source in
    source.draw(StepsDomain(steps: steps), in: .draw)
  }
  property.names = [nil]
  property.origin = Origin(fileID: fileID, filePath: filePath, line: line)
  property.shape = String(reflecting: Steps<S>.self)
  return StatefulProperty(steps: steps, property: property, refusal: steps.refused)
}

/// A stateful test, from `forAll(steps)`: `.tries`, `.seed` and `.example` as on any property,
/// then `.check()`, whose check is the invariants and the steps' own.
public struct StatefulProperty<S> {
  let steps: Steps<S>
  var property: Property<Script<S>>
  /// Why it can't run: a mistake in its steps or in a pin, the first said.
  var refusal: String?

  /// How many random tries to make: 100 unless said. `PROPTASTIC_TRIES` wins over it.
  public func tries(_ count: Int) -> Self {
    var stateful = self
    stateful.property = property.tries(count)
    return stateful
  }

  /// The seed the random tries are drawn from: a new one each run unless said. It wins over
  /// `PROPTASTIC_SEED` (decision 11).
  public func seed(_ seed: UInt64) -> Self {
    var stateful = self
    stateful.property = property.seed(seed)
    return stateful
  }

  /// Steps to take, in order, before the random tries: each `step("deposit", "alice", 1 as
  /// Int64)`, as a failure's `pin it:` line gives them.
  public func example(_ pinned: Step...) -> Self {
    var stateful = self
    do throws(Refused) {
      stateful.property = property.example(try steps.pinned(pinned))
    } catch {
      stateful.refusal = refusal ?? error.reason
    }
    return stateful
  }

  /// Runs it now: the examples, then the random tries, each on a new state. A try fails when an
  /// invariant breaks or a step fails, and the failure is recorded at this line with the steps
  /// shrunk. `check` is `async` (S6): run it with `await` in an `async` test.
  public func check(sourceLocation: SourceLocation = #_sourceLocation) async {
    await check(reporting: .issues(at: sourceLocation), keeping: property.origin, launch: .current)
  }

  /// `check`, its reports going through `reporting`, its files kept by `origin`, its settings read
  /// from `launch`.
  func check(reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:]) async {
    if let refusal {
      reporting.say(refusal)
      return
    }
    await property.check(reporting: reporting, keeping: origin, launch: launch) { script in
      try steps.play(script)
    }
  }
}
