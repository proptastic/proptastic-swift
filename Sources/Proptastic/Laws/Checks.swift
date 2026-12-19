import Foundation
import Testing

/// Three values a law's check is handed, `a`, `b` and `c`, as `.example(a, b, c)` pins them.
struct Trio<Value> {
  var first: Value
  var second: Value
  var third: Value
}

/// A broken law, its message as it's written.
struct Broken: Error, CustomStringConvertible {
  let description: String
}

/// The first warning a law that only warns gave, of all a run's tries.
final class Warned: @unchecked Sendable {
  private let lock = NSLock()
  private var said: String?

  /// Keeps `warning` if it's the first.
  func add(_ warning: String?) {
    lock.withLock { said = said ?? warning }
  }

  var first: String? { lock.withLock { said } }
}

extension Property {
  /// Three values to check the laws on before any random try: `a`, `b` and `c`, as a law's
  /// failure pins them (decision 172). Only `checkEquals()` and `checkOrdering(…)` take them.
  public func example(
    _ first: (repeat each Value), _ second: (repeat each Value), _ third: (repeat each Value)
  ) -> Self {
    var property = self
    property.trios.append(Trio(first: first, second: second, third: third))
    return property
  }

  /// Checks equality's and hashing's laws now, over three values its domain draws, `a`, `b` and
  /// `c`: `forAll(any(Order.self)).checkEquals()`. `b` is drawn again from `a`'s choices one try
  /// in 4, and near it one in 4, and `c` from `b` the same way, so equal and nearly equal values
  /// meet (decisions 151, 171 and 172). Each law fails the property, named in its message:
  /// `reflexive`, a value equals itself; `symmetric`, `a == b` exactly when `b == a`;
  /// `transitive`, `a == b` and `b == c` make `a == c`; `hash`, equal values hash the same, so a
  /// `Set` holds no two equal values and a `Dictionary` finds a key again. A failure shrinks the
  /// three together, and is pinned as `.example(a, b, c)`.
  ///
  /// ```swift
  /// struct Version: Hashable {
  ///   let major: Int
  ///   let minor: Int
  /// }
  ///
  /// let digits = integers(Int.self).atLeast(0).atMost(9)
  /// let versions = domain(digits, digits) { major, minor in Version(major: major, minor: minor) }
  /// await forAll(versions).checkEquals()
  /// ```
  public func checkEquals() async where repeat each Value: Hashable {
    await checkEquals(reporting: .issues(at: origin), keeping: origin, launch: .current)
  }

  /// `checkEquals()`, its reports going through `reporting`, as `check(reporting:…)` runs.
  func checkEquals(reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:])
    async where repeat each Value: Hashable
  {
    let laws = EqualityLaws<(repeat each Value)>(equals: Self.equal, hashed: Self.hashed)
    let checked = Checked(
      called: "checkEquals()", reporting: reporting, origin: origin, launch: launch)
    await lawsChecked(checked, broken: laws.broken) { _ in nil }
  }

  /// Checks `comparator`'s laws now, over three values its domain draws, `a`, `b` and `c`,
  /// drawn as `checkEquals()` draws them: `forAll(versions).checkOrdering(KeyPathComparator(
  /// \.priority))` (decisions 150, 171 and 172). Each law fails the property, named in its
  /// message: `reflexive`, comparing a value with itself gives `.orderedSame`; `antisymmetric`,
  /// comparing two values either way gives opposite orders, or `.orderedSame` both ways;
  /// `transitive`, `a` before `b` and `b` before `c` puts `a` before `c`, and `a` level with `b`
  /// puts them the same way from `c`. A fourth, `consistent with equals`, `.orderedSame` exactly
  /// when `==` says equal, only warns, on stderr, and the run passes. A failure shrinks the three
  /// together, and is pinned as `.example(a, b, c)`.
  ///
  /// ```swift
  /// struct Job: Equatable {
  ///   let name: String
  ///   let priority: Int
  /// }
  ///
  /// let priorities = integers(Int.self).atLeast(1).atMost(3)
  /// let jobs = domain(strings(), priorities, into: Job.init)
  /// await forAll(jobs).checkOrdering(KeyPathComparator(\Job.priority))
  /// ```
  public func checkOrdering<Comparator: SortComparator>(_ comparator: Comparator) async
  where Comparator.Compared == (repeat each Value), repeat each Value: Equatable {
    await checkOrdering(
      comparator, reporting: .issues(at: origin), keeping: origin, launch: .current)
  }

  /// Checks the values' own order's laws now, `<`'s and `==`'s, as `checkOrdering(_:)` checks a
  /// comparator's: `forAll(versions).checkOrdering()`.
  public func checkOrdering() async where repeat each Value: Comparable {
    await checkOrdering(reporting: .issues(at: origin), keeping: origin, launch: .current)
  }

  /// `checkOrdering(_:)`, its reports going through `reporting`, as `check(reporting:…)` runs.
  func checkOrdering<Comparator: SortComparator>(
    _ comparator: Comparator, reporting: Reporting, keeping origin: Origin? = nil,
    launch: Launch = [:]
  ) async where Comparator.Compared == (repeat each Value), repeat each Value: Equatable {
    let checked = Checked(
      called: "checkOrdering(…)", reporting: reporting, origin: origin, launch: launch)
    await ordered(Self.orderLaws(comparator), checked)
  }

  /// `checkOrdering()`, its reports going through `reporting`, as `check(reporting:…)` runs.
  func checkOrdering(reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:])
    async where repeat each Value: Comparable
  {
    let checked = Checked(
      called: "checkOrdering()", reporting: reporting, origin: origin, launch: launch)
    await ordered(Self.ownOrderLaws(), checked)
  }

  /// A comparison's `laws`, run as `checked` says. Unconstrained, and handed laws built apart:
  /// an `async` function that derives a pack's `Equatable` from its `Comparable` frees what Swift
  /// 6.2 allocated for it out of order, and the task traps.
  private func ordered(_ laws: OrderLaws<(repeat each Value)>, _ checked: Checked) async {
    await lawsChecked(checked, broken: laws.broken) { values in
      laws.warned(values) { value in shown(value).flat }
    }
  }

  /// The laws `broken` says of `a`, `b` and `c`, run as `checked` says: the three-value
  /// examples, then the random tries, each three values drawn; a broken law fails the property,
  /// and the first warning `warned` gives is said once, after. A chain with one-value examples
  /// is refused before any try.
  private func lawsChecked(
    _ checked: Checked, broken: @escaping ([(repeat each Value)]) -> String?,
    warned: @escaping ([(repeat each Value)]) -> String?
  ) async {
    guard examples.isEmpty else {
      checked.reporting.say(
        "\(checked.called) draws three values, a, b and c: pin them as .example(a, b, c)")
      return
    }
    let warnings = Warned()
    await threeDraws().check(
      reporting: checked.reporting, keeping: checked.origin, launch: checked.launch
    ) { first, second, third in
      warnings.add(warned([first, second, third]))
      if let law = broken([first, second, third]) { throw Broken(description: law) }
    }
    if let warning = warnings.first { checked.reporting.warn(warning) }
  }

  /// This chain over three draws of its own, `a`, `b` and `c`, the later two drawn again or near
  /// the one before as a law draws them, with its settings and three-value examples.
  func threeDraws() -> Property<(repeat each Value), (repeat each Value), (repeat each Value)> {
    let laws = Laws<(repeat each Value)> { source in draw(source) }
    var three = Property<(repeat each Value), (repeat each Value), (repeat each Value)>(
      refusal: refusal, at: origin
    ) { apart in
      let first = spanned(apart.next()) { source in laws.first(source) }
      let second = spanned(apart.next()) { source in laws.next(source, after: first.drawn) }
      let third = spanned(apart.next()) { source in laws.next(source, after: second.drawn) }
      return (first.value, second.value, third.value)
    }
    three.names = lawNames
    three.tries = tries
    three.seed = seed
    three.shape = shape
    three.examples = trios.map { trio in (trio.first, trio.second, trio.third) }
    return three
  }
}

extension Property where repeat each Value: Equatable {
  /// Whether `one` and `other` are equal, draw by draw, each by its own `==`.
  static var equal: ((repeat each Value), (repeat each Value)) -> Bool {
    { one, other in
      var equal = true
      for (this, that) in repeat (each one, each other) { equal = equal && this == that }
      return equal
    }
  }
}

extension Property where repeat each Value: Hashable {
  /// A value's hash, draw by draw.
  static var hashed: ((repeat each Value)) -> Int {
    { value in
      var hasher = Hasher()
      for part in repeat each value { hasher.combine(part) }
      return hasher.finalize()
    }
  }
}

extension Property where repeat each Value: Equatable {
  /// `comparator`'s laws, against `==`.
  static func orderLaws<Comparator: SortComparator>(_ comparator: Comparator) -> OrderLaws<
    (repeat each Value)
  > where Comparator.Compared == (repeat each Value) {
    OrderLaws(compare: { one, other in comparator.compare(one, other) }, equals: equal)
  }
}

extension Property where repeat each Value: Comparable {
  /// The values' own order's laws, `<`'s against `==`.
  static func ownOrderLaws() -> OrderLaws<(repeat each Value)> {
    OrderLaws(compare: compared, equals: equal)
  }

  /// How `one` sorts against `other`: by the first draw they differ in, each by its own `<`.
  static var compared: ((repeat each Value), (repeat each Value)) -> ComparisonResult {
    { one, other in
      var order = ComparisonResult.orderedSame
      for (this, that) in repeat (each one, each other) {
        order = order == .orderedSame ? placed(this, that) : order
      }
      return order
    }
  }
}

/// How a law's check runs: what it's called, as a refusal names it, and where its reports, files
/// and settings come from.
struct Checked {
  var called: String
  var reporting: Reporting
  var origin: Origin?
  var launch: Launch
}

/// What `draw` draws from `source`, in a span of a draw of its own.
func spanned<Value>(_ source: Source, _ draw: (Source) -> Value) -> Value {
  let span = source.open(.draw)
  defer { source.close(span) }
  return draw(source)
}

/// How `this` sorts against `that`, by `<`.
func placed<Value: Comparable>(_ this: Value, _ that: Value) -> ComparisonResult {
  this < that ? .orderedAscending : that < this ? .orderedDescending : .orderedSame
}
