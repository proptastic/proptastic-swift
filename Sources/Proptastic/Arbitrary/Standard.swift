// The standard library's types by type, each drawn as its word draws it: the integers as
// `integers(T.self)`, `Float` as `floats()`, `Double` as `doubles()`, `Bool` as `booleans()`, a
// `String` as `strings()`, an `Optional` as `optionals(…)`, and `Array`, `Set` and `Dictionary` as
// `lists`, `sets` and `maps`. A `Character` has no word of its own (decision 88): it's drawn as one
// character of `strings()`.

extension Arbitrary where Self: FixedWidthInteger {
  /// Every value, as `integers(T.self)` draws it.
  public static func arbitrary(from source: Source, byType: ByType) -> Self {
    source.draw(integers(Self.self))
  }
}

extension Int: Arbitrary {}
extension Int8: Arbitrary {}
extension Int16: Arbitrary {}
extension Int32: Arbitrary {}
extension Int64: Arbitrary {}
extension Int128: Arbitrary {}
extension UInt: Arbitrary {}
extension UInt8: Arbitrary {}
extension UInt16: Arbitrary {}
extension UInt32: Arbitrary {}
extension UInt64: Arbitrary {}
extension UInt128: Arbitrary {}

extension Float: Arbitrary {
  /// Every `Float`, as `floats()` draws it.
  public static func arbitrary(from source: Source, byType: ByType) -> Float {
    source.draw(floats())
  }
}

extension Double: Arbitrary {
  /// Every `Double`, as `doubles()` draws it.
  public static func arbitrary(from source: Source, byType: ByType) -> Double {
    source.draw(doubles())
  }
}

extension Bool: Arbitrary {
  /// `false` or `true`, as `booleans()` draws it.
  public static func arbitrary(from source: Source, byType: ByType) -> Bool {
    source.draw(booleans())
  }
}

extension Character: Arbitrary {
  /// One character as `strings()` draws each, one choice in strings' order, `a` the simplest; at
  /// random, an edge character one time in four.
  public static func arbitrary(from source: Source, byType: ByType) -> Character {
    source.draw(CodePoints.all)
  }
}

extension String: Arbitrary {
  /// A string as `strings()` draws one, `""` the simplest, each character in strings' order,
  /// leaning to an edge character one time in four.
  public static func arbitrary(from source: Source, byType: ByType) -> String {
    source.draw(Proptastic.strings())
  }
}

extension Optional: Arbitrary where Wrapped: Arbitrary {
  /// As `optionals(…)` draws: `nil` first, then a value, three tries in four. Past 4 levels deep in
  /// a type that holds itself through it, `nil`, from no choice, so the draw ends.
  public static func arbitrary(from source: Source, byType: ByType) -> Wrapped? {
    if byType.tooDeep(Wrapped.self) {
      return nil
    }
    let optional = source.open(.optional)
    defer { source.close(optional) }
    return source.flag(0.75) ? byType.draw(Wrapped.self, from: source) : nil
  }

  /// The wrapped type.
  public static func holds(_ parts: inout Parts) {
    parts.holds(Wrapped.self)
  }
}

extension Array: Arbitrary where Element: Arbitrary {
  /// As `lists(…)` draws one: each element after a flag of 1, ended by a flag of 0, at most 100;
  /// fewer the deeper it is in a type that holds itself.
  public static func arbitrary(from source: Source, byType: ByType) -> [Element] {
    var drawn: [Element] = []
    gathered(source, .list, more: byType.more(Element.holds)) {
      drawn.append(byType.draw(Element.self, from: source))
      return drawn.count
    }
    return drawn
  }

  /// The element's type.
  public static func holds(_ parts: inout Parts) {
    parts.holds(Element.self)
  }
}

extension Set: Arbitrary where Element: Arbitrary {
  /// As `sets(…)` draws one: each element after a flag of 1, ended by a flag of 0, one drawn again
  /// dropped, at most 100; fewer the deeper it is in a type that holds itself.
  public static func arbitrary(from source: Source, byType: ByType) -> Set<Element> {
    var drawn: Set<Element> = []
    gathered(source, .set, more: byType.more(Element.holds)) {
      drawn.insert(byType.draw(Element.self, from: source))
      return drawn.count
    }
    return drawn
  }

  /// The element's type.
  public static func holds(_ parts: inout Parts) {
    parts.holds(Element.self)
  }
}

extension Dictionary: Arbitrary where Key: Arbitrary, Value: Arbitrary {
  /// As `maps(…)` draws one: each entry after a flag of 1, its key then its value, ended by a flag
  /// of 0, a key drawn again keeping its first value, at most 100; fewer the deeper it is in a type
  /// that holds itself.
  public static func arbitrary(from source: Source, byType: ByType) -> [Key: Value] {
    var drawn: [Key: Value] = [:]
    gathered(source, .map, more: byType.more { parts in holds(&parts) }) {
      let key = byType.draw(Key.self, from: source)
      let value = byType.draw(Value.self, from: source)
      drawn[key] = drawn[key] ?? value
      return drawn.count
    }
    return drawn
  }

  /// The key's type and the value's.
  public static func holds(_ parts: inout Parts) {
    parts.holds(Key.self)
    parts.holds(Value.self)
  }
}

/// The labels of a collection's span and of each element's, and its kind in the sizes counted.
private struct Gathered {
  let whole: Label
  let each: Label
  let kind: SizedKind

  static let list = Gathered(whole: .list, each: .element, kind: .list)
  static let set = Gathered(whole: .set, each: .element, kind: .set)
  static let map = Gathered(whole: .map, each: .entry, kind: .map)
}

/// Elements by `add`, each after a flag of 1 with chance `more`, until a flag of 0 or `add` says
/// there are 100: in `what`'s span, each element in its own from its flag, as `lists(…)` marks them.
private func gathered(
  _ source: Source, _ what: Gathered, more: Double, _ add: () -> Int
) {
  let whole = source.open(what.whole)
  let itself = source.measured.sizing()
  var count = 0
  defer {
    source.measured.sized(itself, what.kind, count)
    source.close(whole)
  }
  while count < maxSize {
    let flag = source.mark
    guard source.flag(more) else { break }
    let each = source.open(what.each, from: flag)
    count = add()
    source.close(each)
  }
}
