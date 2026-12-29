extension StatefulProperty where S: AnyObject & Sendable {
  /// Runs the steps on `count` threads at once, 1 to 8, sharing one state: each try draws some
  /// steps to take first, on one thread, then each thread's, and runs them on every schedule with
  /// at most 2 preemptions, fewest first, up to 1,000 a try. Only one thread runs at a time, and
  /// proptastic switches threads only at points it sees: before each step but a thread's first. A
  /// schedule fails on a thread that doesn't come back to a point in 10 seconds, on a step's own
  /// failure on its thread, and on an invariant broken on the state the threads left. The state is
  /// a class the code under test guards itself, shared by every thread, as is what the steps
  /// capture. Where a step awaits, each thread's steps run in a task of their own, one job of any
  /// task at a time, every suspension a point.
  ///
  /// ```swift
  /// final class Account: @unchecked Sendable {
  ///   let lock = Proptastic.lock("account")
  ///   var balance = 100
  ///
  ///   func withdraw(_ amount: Int) -> Bool {
  ///     lock.withLock { _ in
  ///       guard balance >= amount else { return false }
  ///       balance -= amount
  ///       return true
  ///     }
  ///   }
  /// }
  ///
  /// let withdrawals = steps { Account() }
  ///   .step("withdraw", integers(Int.self).atLeast(1).atMost(100)) { account, amount in
  ///     record(account.withdraw(amount))
  ///   }
  ///   .invariant("never overdrawn") { account in account.balance >= 0 }
  /// await forAll(withdrawals).threads(2).check()
  /// ```
  public func threads(_ count: Int) -> ThreadedProperty<S> {
    ThreadedProperty(self, on: count)
  }
}

/// A stateful test's steps on threads, from `forAll(steps).threads(n)`: `.tries`, `.seed` and
/// `.example` as on any property, then `.check()`.
public struct ThreadedProperty<S: AnyObject & Sendable> {
  let steps: Steps<S>
  let count: Int
  var property: Property<Threaded<S>>
  /// Why it can't run: a mistake in its steps, its threads or a pin, the first said.
  var refusal: String?

  /// `stateful`'s steps on `count` threads, with the tries, if it said any, and seed it was set
  /// to: unless said, 100 tries, as each runs many schedules, not the stateful default.
  init(_ stateful: StatefulProperty<S>, on count: Int) {
    steps = stateful.steps
    self.count = count
    let (steps, threads) = (stateful.steps, count)
    let asItGoes = steps.asItGoes
    property = Property<Threaded<S>>(refusal: nil, at: stateful.property.origin) { apart in
      let source = apart.next()
      guard !asItGoes else { return Threaded(lent: source, count: threads) }
      return source.draw(ThreadsDomain(steps: steps, count: threads), in: .draw)
    }
    property.names = [nil]
    property.unit = .threadedRuns
    property.shape = stateful.property.shape + ".threads(\(count))"
    property.tries = stateful.property.tries
    property.seed = stateful.property.seed
    property.own = stateful.property.own
    property.allowed = stateful.property.allowed
    refusal = stateful.refusal ?? refused(stateful, on: count) ?? stateful.unlimited
  }

  /// How many random tries to make: 100 unless said. `PROPTASTIC_TRIES` wins over it.
  public func tries(_ count: Int) -> Self {
    var threaded = self
    threaded.property = property.tries(count)
    return threaded
  }

  /// The seed the random tries are drawn from: a new one each run unless said. It wins over
  /// `PROPTASTIC_SEED`.
  public func seed(_ seed: UInt64) -> Self {
    var threaded = self
    threaded.property = property.seed(seed)
    return threaded
  }

  /// Its own name, `.id("purse-on-threads")`: letters, digits, `.`, `_` and `-`. Its corpus is
  /// keyed on it, not the test's name, so renaming or moving the test keeps its entries.
  public func id(_ name: String) -> Self {
    var threaded = self
    threaded.property = property.id(name)
    threaded.refusal = refusal ?? threaded.property.refusal
    return threaded
  }

  /// Steps to take before the random tries, as a failure's `pin it:` line gives them: perhaps a
  /// `first([…])`, then a `thread([…])` for each thread. A pin holds no schedule: it runs on every
  /// schedule too.
  public func example(_ parts: Part...) -> Self {
    var threaded = self
    do throws(Refused) {
      threaded.property = property.example(try steps.pinned(parts, on: count))
    } catch {
      threaded.refusal = refusal ?? error.reason
    }
    return threaded
  }

  /// Says a health check is fine for it, and why, as a property's `.allow(…)` does.
  public func allow(_ check: String, _ reason: String) -> Self {
    var threaded = self
    threaded.property = property.allow(check, reason)
    threaded.refusal = refusal ?? threaded.property.refusal
    return threaded
  }

  /// Says where the example before it came from, `.via("issue 123")`: shown if it fails.
  public func via(_ text: String) -> Self {
    var threaded = self
    threaded.property = property.via(text)
    threaded.refusal = refusal ?? threaded.property.refusal
    return threaded
  }

  /// Runs it now: the examples, then the random tries, each on every schedule. A failure is
  /// recorded at the line of `forAll(…)` with the steps shrunk and their interleaving; a pass
  /// prints what it searched and checked, and how sure it is. `check` is `async`: run it with
  /// `await` in an `async` test.
  public func check() async {
    await check(reporting: .issues(at: property.origin), keeping: property.origin, launch: .current)
  }

  /// Runs it now, as `check()` does, and checks each step's answer against a model too: some order
  /// of the steps, one at a time on a state `model` gives, must end every step as it ended on the
  /// code. The model is of the state's own class, plain and with no locks, as only one thread uses
  /// it: where the code and the model share a protocol, a class holding either; else a class both
  /// derive from. It finds what the threads can't: a step that's wrong on one thread as well.
  ///
  /// Only the steps' answers are compared with the model's, so a step has to `record(…)` what it
  /// saw.
  ///
  /// ```swift
  /// class Tickets: @unchecked Sendable {
  ///   var sold = 0
  ///
  ///   func sell() -> Int {
  ///     sold += 1
  ///     return sold
  ///   }
  /// }
  ///
  /// final class Booth: Tickets, @unchecked Sendable {
  ///   let lock = Proptastic.lock("booth")
  ///
  ///   override func sell() -> Int { lock.withLock { _ in super.sell() } }
  /// }
  ///
  /// let booth = steps { Booth() as Tickets }
  ///   .step("sell") { tickets in record(tickets.sell()) }
  /// await forAll(booth).threads(2).follows { Tickets() }
  /// ```
  public func follows(_ model: @escaping () -> S) async {
    await check(
      reporting: .issues(at: property.origin), keeping: property.origin, launch: .current,
      model: steps.on(model))
  }

  /// `check`, its reports going through `reporting`, its files kept by `origin`, its settings read
  /// from `launch`, each schedule's answers `model`'s too where there's one.
  func check(
    reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:],
    model: Steps<S>? = nil
  ) async {
    if let refusal {
      reporting.say(refusal)
      return
    }
    let searched = Searched(
      on: count, holding: steps.invariants.map(\.name), followed: model != nil)
    await property.check(
      reporting: reporting, keeping: origin, launch: launch, following: searched
    ) { run in
      try steps.play(run, into: searched, following: model)
    }
  }
}

/// Why `stateful` can't run on `count` threads: too few or too many, or examples pinned on one.
private func refused<S>(_ stateful: StatefulProperty<S>, on count: Int) -> String? {
  guard (1...mostThreads).contains(count) else {
    return "proptastic: .threads(n) takes 1 to \(mostThreads) threads: \(count)"
  }
  guard stateful.property.places == nil else {
    return "proptastic: .inEveryState { … } visits states on one thread: take off .threads(n)"
  }
  guard stateful.property.examples.isEmpty else {
    return "proptastic: an example of steps on threads is thread([…])s, after .threads(n)"
  }
  return nil
}
