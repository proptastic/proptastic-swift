/// Starts a stateful test of `steps`: `forAll(purse).check()`, with `.tries`, `.seed` and
/// `.example` as on any property.
public func forAll<S>(
  _ steps: Steps<S>, fileID: String = #fileID, filePath: String = #filePath, line: Int = #line
) -> StatefulProperty<S> {
  let origin = Origin(fileID: fileID, filePath: filePath, line: line)
  let asItGoes = steps.asItGoes
  var property = Property<Script<S>>(refusal: nil, at: origin) { (apart: Apart) -> Script<S> in
    let source = apart.next()
    return asItGoes || source.followed
      ? Script(lent: source) : source.draw(StepsDomain(steps: steps), in: .draw)
  }
  property.names = [nil]
  property.stateful = true
  property.unit = .runs
  property.byDefault = statefulTries(
    steps: steps.kinds.reduce(0) { total, kind in total + kind.cases })
  property.shape = String(reflecting: Steps<S>.self)
  return StatefulProperty(steps: steps, property: property, refusal: steps.refused)
}

/// A stateful test, from `forAll(steps)`: `.tries`, `.seed` and `.example` as on any property, then
/// `.check()`, whose check is the invariants and the steps' own. Unless it says, it makes 500 tries
/// for each step it can take, and at least 1,000; on `.threads(n)`, 100.
public struct StatefulProperty<S> {
  let steps: Steps<S>
  var property: Property<Script<S>>
  /// Why it can't run: a mistake in its steps or in a pin, the first said.
  var refusal: String?
  /// The actions of the spec it follows that `.unreachable` says its steps can't reach, and why.
  var unreachable: [Unreachable] = []

  /// How many random tries to make: unless said, 500 for each step it can take and at least 1,000,
  /// as a bug needs its steps in an order. `PROPTASTIC_TRIES` wins over it.
  public func tries(_ count: Int) -> Self {
    var stateful = self
    stateful.property = property.tries(count)
    return stateful
  }

  /// The seed the random tries are drawn from: a new one each run unless said. It wins over
  /// `PROPTASTIC_SEED`.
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

  /// Runs the steps to every state they can reach, in place of random tries, so a pass has checked
  /// them all: `.inEveryState { desk in desk.snapshot }`. `state` gives all that the next step
  /// depends on, and tells one state from another. From each state it takes every step there is to
  /// take, the states fewest steps in first, so the first failure is in as few steps as any. The
  /// seed draws nothing.
  ///
  /// It's for a small model: one with more states than 100,000 runs visit, or as many as
  /// ``limit(_:)`` says, or with states past 50 steps in, fails, saying how far it got. So does one
  /// whose `state` leaves out something the next step depends on, where two runs to a state are
  /// seen to go on differently.
  ///
  /// ```swift
  /// // Three lamps, each on or off, and never all on: seven states.
  /// let lamps = steps { Set<Int>() }
  ///   .step("press", integers(Int.self).atLeast(1).atMost(3)) { lamps, lamp in
  ///     if lamps.remove(lamp) == nil && lamps.count < 2 { lamps.insert(lamp) }
  ///   }
  ///   .invariant("never all on") { lamps in lamps.count < 3 }
  /// await forAll(lamps).inEveryState { lamps in lamps }.check()
  /// ```
  public func inEveryState(_ state: @escaping (S) -> some Hashable) -> Self {
    let places = Places()
    var ending = steps
    ending.visiting(places, state)
    var stateful = StatefulProperty(
      steps: ending, property: property, refusal: refusal, unreachable: unreachable)
    stateful.property.places = places
    return stateful
  }

  /// ``inEveryState(_:)`` by another name: for all desks, omnistatewise.
  ///
  /// ```swift
  /// let lamp = steps { false }.step("press") { on in on.toggle() }
  /// await forAll(lamp).omnistatewise { on in on }.check()
  /// ```
  public func omnistatewise(_ state: @escaping (S) -> some Hashable) -> Self {
    inEveryState(state)
  }

  /// The most runs ``inEveryState(_:)`` may take to visit every state, in place of 100,000:
  /// `.inEveryState { … }.limit(1_000_000)`. It may take as many again, up to 100,000, to check
  /// that runs to one state go on alike. A model of more states takes longer: a failure that ran
  /// out says how many states it reached.
  ///
  /// ```swift
  /// let dial = steps { 0 }.step("turn", integers(Int.self).atLeast(0).atMost(9)) { at, by in
  ///   at = (at + by) % 40
  /// }
  /// await forAll(dial).inEveryState { at in at }.limit(400_000).check()
  /// ```
  public func limit(_ runs: Int) -> Self {
    var stateful = self
    stateful.property.mostRuns = runs
    if runs < 1 {
      stateful.refusal = refusal ?? "proptastic: .limit(n) takes at least 1 run: \(runs)"
    }
    return stateful
  }

  /// Why a limit is refused where no state is to be visited: it would say nothing.
  var unlimited: String? {
    guard property.mostRuns != nil, property.places == nil else { return nil }
    return "proptastic: .limit(…) is how many runs .inEveryState { … } may take to visit every "
      + "state: add that, or say how many random runs to make with .tries(…)"
  }

  /// Runs it now: the examples, then the random tries, each on a new state. A try fails when an
  /// invariant breaks or a step fails, and the failure is recorded at the line of `forAll(…)` with
  /// the steps shrunk. `check` is `async`: run it with `await` in an `async` test.
  public func check() async {
    await check(reporting: .issues(at: property.origin), keeping: property.origin, launch: .current)
  }

  /// `check`, its reports going through `reporting`, its files kept by `origin`, its settings read
  /// from `launch`.
  func check(reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:]) async {
    if let refusal = refusal ?? unlimited {
      reporting.say(refusal)
      return
    }
    await property.check(reporting: reporting, keeping: origin, launch: launch) { script in
      try steps.play(script)
    }
  }
}

extension Steps {
  /// Tells `places` of the state each run ends at, as `state` gives it, and, where a search follows
  /// the run, of each it passes.
  mutating func visiting(_ places: Places, _ state: @escaping (S) -> some Hashable) {
    ending = { ended, taken in places.ended(at: AnyHashable(state(ended)), after: taken) }
    stepping = { reached, source, from in
      places.stepped(source, from: from) { AnyHashable(state(reached)) }
    }
  }
}
