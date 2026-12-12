/// What a property draws its values from: each value made of choices from the try's `Source`, so
/// the same choices draw the same value, and a choice of 0 draws the simplest.
public protocol Domain<Value> {
  /// What the domain draws.
  associatedtype Value

  /// A value, drawn from `source`'s choices and nothing else.
  func draw(_ source: Source) -> Value
}
