/// Starts a stateful test of `steps`: `forAll(purse).check()`, with `.tries`, `.seed` and
/// `.example` as on any property.
public func forAll<S>(
  _ steps: Steps<S>, fileID: String = #fileID, filePath: String = #filePath, line: Int = #line
) -> StatefulProperty<S> {
  let origin = Origin(fileID: fileID, filePath: filePath, line: line)
  let asItGoes = steps.asItGoes
  var property = Property<Script<S>>(refusal: nil, at: origin) { (apart: Apart) -> Script<S> in
    let source = apart.next()
    return asItGoes ? Script(lent: source) : source.draw(StepsDomain(steps: steps), in: .draw)
  }
  property.names = [nil]
  property.stateful = true
  property.unit = .runs
  property.byDefault = statefulTries(steps: steps.kinds.count)
  property.shape = String(reflecting: Steps<S>.self)
  return StatefulProperty(steps: steps, property: property, refusal: steps.refused)
}

/// A stateful test, from `forAll(steps)`: `.tries`, `.seed` and `.example` as on any property,
/// then `.check()`, whose check is the invariants and the steps' own. Unless it says, it makes 500
/// tries for each step it can take, and at least 1,000; on `.threads(n)`, 100 (decision 185).
public struct StatefulProperty<S> {
  let steps: Steps<S>
  var property: Property<Script<S>>
  /// Why it can't run: a mistake in its steps or in a pin, the first said.
  var refusal: String?
  /// The actions of the spec it follows that `.unreachable` says its steps can't reach, and why.
  var unreachable: [Unreachable] = []

  /// How many random tries to make: unless said, 500 for each step it can take and at least
  /// 1,000, as a bug needs its steps in an order (decision 185). `PROPTASTIC_TRIES` wins over it.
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

  /// Its own name, `.id("purse-steps")`: letters, digits, `.`, `_` and `-`. Its corpus is keyed
  /// on it, not the test's name, so renaming or moving the test keeps its entries.
  public func id(_ name: String) -> Self {
    var stateful = self
    stateful.property = property.id(name)
    stateful.refusal = refusal ?? stateful.property.refusal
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

  /// Steps as records to take, in order, before the random tries: each a value of the domain
  /// `steps(start, domain, take)` draws them from, `Operation.deposit(to: "alice", amount: 1 as
  /// Int64)`, as a failure's `pin it:` line gives them.
  public func example<each R>(_ records: repeat each R) -> Self {
    var given: [Any] = []
    repeat given.append(each records)
    var stateful = self
    do throws(Refused) {
      stateful.property = property.example(try steps.pinned(records: given))
    } catch {
      stateful.refusal = refusal ?? error.reason
    }
    return stateful
  }

  /// Says a health check is fine for it, and why, as a property's `.allow(…)` does.
  public func allow(_ check: String, _ reason: String) -> Self {
    var stateful = self
    stateful.property = property.allow(check, reason)
    stateful.refusal = refusal ?? stateful.property.refusal
    return stateful
  }

  /// Says where the example before it came from, `.via("issue 123")`: shown if it fails.
  public func via(_ text: String) -> Self {
    var stateful = self
    stateful.property = property.via(text)
    stateful.refusal = refusal ?? stateful.property.refusal
    return stateful
  }

  /// Runs it now: the examples, then the random tries, each on a new state. A try fails when an
  /// invariant breaks or a step fails, and the failure is recorded at the line of `forAll(…)`
  /// with the steps shrunk. `check` is `async` (S6): run it with `await` in an `async` test.
  public func check() async {
    await check(reporting: .issues(at: property.origin), keeping: property.origin, launch: .current)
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
