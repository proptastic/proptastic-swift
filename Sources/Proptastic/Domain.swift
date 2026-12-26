/// What goes where a domain goes: any ``Domain``, or a range of numbers, `1...100` or `0..<n`, with
/// its Swift meaning. A range is this, not a `Domain`, so it stays a plain sequence: `(1...6).map {
/// $0 * 2 }` keeps its meaning in a test file that uses proptastic. It's what a step's argument
/// most often is, too.
public protocol IntoDomain<Value>: Argument {
  /// What it draws.
  associatedtype Value
  /// The domain it becomes.
  associatedtype AsDomain: Domain where AsDomain.Value == Value

  /// It, as a domain.
  var asDomain: AsDomain { get }
}

extension Domain {
  /// A domain is its own domain.
  public var asDomain: Self { self }
}

/// What a property draws its values from: each value made of choices from the try's ``Source``, so
/// the same choices draw the same value, and a choice of 0 draws the simplest.
public protocol Domain<Value>: IntoDomain where AsDomain == Self {
  /// What the domain draws.
  associatedtype Value

  /// A value, drawn from `source`'s choices and nothing else.
  func draw(_ source: Source) -> Value
}

/// A domain that can be built with no values, `integers().atLeast(10).atMost(1)`: it says so when
/// its property runs, in place of trapping where it's built, so the test fails with the reason.
protocol Refusing {
  /// Why the domain has no values; nil when it has some.
  var refusal: String? { get }
}

/// Why `domain` has no values, where it can say before drawing; nil when it has some, or can't
/// tell, as a domain of your own can't.
func refusal(of domain: some IntoDomain) -> String? {
  (domain.asDomain as? any Refusing)?.refusal
}

/// A domain that can say which choices its plain path, edges aside, draws a value from: so an
/// edge drawn as one is ordered by its value, and shrinking can leave it (decision 80).
protocol PlainChoosing<Value>: Domain {
  /// The choices that draw `value` with no edge; nil where the domain can't draw it so.
  func plainChoices(of value: Value) -> [UInt64]?
}

/// The choices `domain`'s plain path draws `value` from; nil where the domain can't say.
func plainChoices<D: Domain>(of domain: D, _ value: D.Value) -> [UInt64]? {
  (domain as? any PlainChoosing<D.Value>)?.plainChoices(of: value)
}

/// A domain that picks between several cases, which steps given as values count one each for their
/// tries (decision 185).
protocol Casing {
  /// How many cases it picks between.
  var cases: Int { get }
}

/// How many cases `domain` picks between: an `@Arbitrary` enum's, `oneOf`'s parts' added up, those
/// among `elements`, and otherwise one.
func cases(of domain: some IntoDomain) -> Int {
  (domain.asDomain as? any Casing)?.cases ?? 1
}
