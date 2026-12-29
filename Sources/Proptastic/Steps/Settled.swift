/// A type whose values, once drawn, always say the same, whatever its type parameters: one that
/// holds no reference to an object a step could change.
private protocol Settled {
  static var settled: Bool { get }
}

extension String: Settled { fileprivate static var settled: Bool { true } }
extension Character: Settled { fileprivate static var settled: Bool { true } }

extension Optional: Settled { fileprivate static var settled: Bool { isSettled(Wrapped.self) } }
extension Array: Settled { fileprivate static var settled: Bool { isSettled(Element.self) } }
extension Set: Settled { fileprivate static var settled: Bool { isSettled(Element.self) } }

extension Dictionary: Settled {
  fileprivate static var settled: Bool { isSettled(Key.self) && isSettled(Value.self) }
}

/// Whether a value of `type`, once drawn, always says the same, so how a failure shows it can wait
/// until one does: numbers and what's made of them alone, text, and collections of those. Anything
/// else may hold an object that taking the step changes.
func isSettled<T>(_ type: T.Type) -> Bool {
  if let known = type as? any Settled.Type { return known.settled }
  return _isPOD(type)
}
