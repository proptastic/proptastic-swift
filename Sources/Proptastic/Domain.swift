/// What goes where a domain goes: any `Domain`, or a range of numbers, `1...100` or `0..<n`, with
/// its Swift meaning (decision 10). A range is this, not a `Domain`, so it stays a plain sequence:
/// `(1...6).map { $0 * 2 }` keeps its meaning in a test file that uses proptastic.
public protocol IntoDomain<Value> {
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

/// What a property draws its values from: each value made of choices from the try's `Source`, so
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
