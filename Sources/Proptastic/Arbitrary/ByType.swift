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

  /// Where the part drawn next is: the value of an enum's case, whose first opens the record's span
  /// that the case's values are fields of, or anywhere else, in no span of its own.
  private enum Place {
    case elsewhere
    case newCase
    case openCase(Int?)
  }

  /// The domain each field given its own is drawn from, by its key path.
  private let given: [AnyKeyPath: Any]
  /// What the draw is from, for the span a record opens.
  private let source: Source
  private var place = Place.elsewhere
  /// The types being drawn, outermost first.
  private var drawing: [Drawing] = []
  /// How many ways back into a type the draw is inside.
  private(set) var deep = 0

  init(given: [AnyKeyPath: Any], from source: Source) {
    self.given = given
    self.source = source
  }

  /// A value of `type`, by its type: in a field's span where it's a value of an enum's case.
  public func draw<T: Arbitrary>(_ type: T.Type, from source: Source) -> T {
    switch place {
    case .elsewhere: return T.arbitrary(from: source, byType: self)
    case .newCase: place = .openCase(source.open(.record))
    case .openCase: break
    }
    let ours = place
    place = .elsewhere
    let field = source.open(.field)
    defer {
      source.close(field)
      place = ours
    }
    return T.arbitrary(from: source, byType: self)
  }

  /// The field at `field`, in a field's span: from the domain a `.with` gave it, else by its type.
  public func field<S, F: Arbitrary>(_ field: KeyPath<S, F>, from source: Source) -> F {
    let span = source.open(.field)
    defer { source.close(span) }
    if let domain = given[field] as? (Source) -> F {
      return domain(source)
    }
    return draw(F.self, from: source)
  }

  /// A record of type `type`, its fields drawn by `make`, in a record's span and inside `type`: so
  /// a part that holds it again knows how deep it is.
  public func record<S>(_ type: S.Type, _ make: () -> S) -> S {
    let back = enter(type)
    let record = source.open(.record)
    defer {
      source.close(record)
      leave(back)
    }
    return make()
  }

  /// A value of `type`: one of `cases`, each as likely, the first the simplest, as `oneOf` picks.
  /// Past 4 levels inside a type that holds itself, only the cases that hold no type being drawn
  /// are picked, where there's one. The pick and the case's values are in a variant's span, the
  /// values the fields of a record.
  public func oneOf<S>(_ type: S.Type, from source: Source, _ cases: [Variant<S>]) -> S {
    let back = enter(type)
    let variant = source.open(.variant)
    let outer = place
    defer {
      if case .openCase(let record) = place { source.close(record) }
      place = outer
      source.close(variant)
      leave(back)
    }
    let ending = deep >= deepest ? cases.filter { each in !reachesBack(each.holds) } : cases
    let picked = ending.isEmpty ? cases : ending
    let one = picked[Int(source.pick(among: picked.count) { _ in 1 })]
    place = .newCase
    return one.draw(source, self)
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
  /// How many cases the type asked has, if it's an enum by `@Arbitrary`; else 1.
  private(set) var ownCases = 1

  /// Adds `type`, and the types it holds, unless it's here already.
  public mutating func holds<T: Arbitrary>(_ type: T.Type) {
    if reached.insert(ObjectIdentifier(type)).inserted {
      let own = ownCases
      T.holds(&self)
      ownCases = own
    }
  }

  /// Says the type is an enum of `count` cases: what `@Arbitrary` writes.
  @_documentation(visibility: internal)
  public mutating func cases(_ count: Int) {
    ownCases = count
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
