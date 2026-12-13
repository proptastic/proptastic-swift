/// How many levels deep a type that holds itself is drawn before an enum of it draws only the cases
/// that end it, and a collection of it draws its fewest (Java's `ByType.DEEP`).
let deepest = 4

/// One draw by type: what `any(T.self)` hands `Arbitrary.arbitrary`, to draw each part by its type,
/// so the fields `.with` names are reached wherever they are, and a type that holds itself ends.
public final class ByType {
  /// A type being drawn, and whether it was already being drawn further out: a way back into it.
  private struct Drawing {
    let type: ObjectIdentifier
    let back: Bool
  }

  /// The domain each field given its own is drawn from, by its key path.
  private let given: [AnyKeyPath: Any]
  /// The types being drawn, outermost first.
  private var drawing: [Drawing] = []
  /// How many ways back into a type the draw is inside.
  private(set) var deep = 0

  init(given: [AnyKeyPath: Any]) {
    self.given = given
  }

  /// A value of `type`, by its type.
  public func draw<T: Arbitrary>(_ type: T.Type, from source: Source) -> T {
    T.arbitrary(from: source, byType: self)
  }

  /// The field at `field`: from the domain a `.with` gave it, else by its type.
  public func field<S, F: Arbitrary>(_ field: KeyPath<S, F>, from source: Source) -> F {
    if let domain = given[field] as? (Source) -> F {
      return domain(source)
    }
    return draw(F.self, from: source)
  }

  /// A record of type `type`, its fields drawn by `make`, inside `type`: so a part that holds it
  /// again knows how deep it is.
  public func record<S>(_ type: S.Type, _ make: () -> S) -> S {
    let back = enter(type)
    defer { leave(back) }
    return make()
  }

  /// A value of `type`: one of `cases`, each as likely, the first the simplest, as `oneOf` picks.
  /// Past 4 levels inside a type that holds itself, only the cases that hold no type being drawn
  /// are picked, where there's one.
  public func oneOf<S>(_ type: S.Type, from source: Source, _ cases: [Variant<S>]) -> S {
    let back = enter(type)
    defer { leave(back) }
    let ending = deep >= deepest ? cases.filter { each in !reachesBack(each.holds) } : cases
    let picked = ending.isEmpty ? cases : ending
    return picked[Int(source.even(UInt64(picked.count - 1)))].draw(source, self)
  }

  /// A collection of `Element`s' chance of one more element: as a list's, unless the element
  /// holds a type being drawn, when each level deep draws a quarter as many on average, so a
  /// tree's expected size is finite: 7 at the top, then under 2, then under 1.
  func more(_ holds: (inout Parts) -> Void) -> Double {
    guard reachesBack(holds) else { return moreChance }
    let level = min(deep, deepest - 1)
    let average = moreChance / (1 - moreChance) / Double(1 << (2 * level))
    return average / (1 + average)
  }

  /// Whether an optional `Wrapped` is past 4 levels and holds a type being drawn: then it's `nil`,
  /// so a struct that holds itself through an `Optional` ends.
  func tooDeep<Wrapped: Arbitrary>(_ type: Wrapped.Type) -> Bool {
    deep >= deepest && reachesBack(Wrapped.holds)
  }

  /// Whether what `holds` adds reaches a type being drawn.
  private func reachesBack(_ holds: (inout Parts) -> Void) -> Bool {
    var parts = Parts()
    holds(&parts)
    return drawing.contains { each in parts.reached.contains(each.type) }
  }

  /// Notes that `type` is being drawn, and whether that's a way back into it.
  func enter<S>(_ type: S.Type) -> Bool {
    let id = ObjectIdentifier(type)
    let back = drawing.contains { each in each.type == id }
    drawing.append(Drawing(type: id, back: back))
    deep += back ? 1 : 0
    return back
  }

  /// Notes that the type `enter` noted is drawn.
  func leave(_ back: Bool) {
    drawing.removeLast()
    deep -= back ? 1 : 0
  }
}

/// The types a type holds, at any depth, each once, and the fields it draws by key path: what
/// `Arbitrary.holds` adds to.
public struct Parts {
  /// Each type held.
  private(set) var reached: Set<ObjectIdentifier> = []
  /// Each field drawn, by its key path.
  private(set) var fields: Set<AnyKeyPath> = []

  /// Adds `type`, and the types it holds, unless it's here already.
  public mutating func holds<T: Arbitrary>(_ type: T.Type) {
    if reached.insert(ObjectIdentifier(type)).inserted {
      T.holds(&self)
    }
  }

  /// Adds the field at `field`, and its type.
  public mutating func holds<S, F: Arbitrary>(_ field: KeyPath<S, F>) {
    fields.insert(field)
    holds(F.self)
  }

  /// Whether `type` is here.
  func reached<T>(_ type: T.Type) -> Bool {
    reached.contains(ObjectIdentifier(type))
  }
}

/// One case of an enum drawn by type: the types it holds, and how it's drawn. What `@Arbitrary`
/// writes for each.
public struct Variant<S> {
  let holds: (inout Parts) -> Void
  let draw: (Source, ByType) -> S

  /// The case that holds what `holds` adds, drawn by `draw`.
  public init(
    holds: @escaping (inout Parts) -> Void, draw: @escaping (Source, ByType) -> S
  ) {
    self.holds = holds
    self.draw = draw
  }
}
