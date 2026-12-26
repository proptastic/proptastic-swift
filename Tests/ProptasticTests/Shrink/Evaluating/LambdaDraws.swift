@testable import Proptastic

/// How a property's term is drawn.
enum TermWay: String, CaseIterable {
  /// Any term, by its type: the property's precondition rejects one that has no type.
  case any = "Any"
  /// Closed, well-typed terms only: a type first, then a term that has it.
  case valid = "Valid"
}

/// The types as a person has them, drawn by hand as `@Arbitrary` would draw them.
private indirect enum AnyLambdaType: Arbitrary {
  case bool
  case fun(AnyLambdaType, AnyLambdaType)

  var type: LambdaType {
    switch self {
    case .bool: .bool
    case .fun(let from, let result): .fun(from.type, result.type)
    }
  }

  static func arbitrary(from source: Source, byType: ByType) -> AnyLambdaType {
    byType.oneOf(
      AnyLambdaType.self, from: source,
      [
        Variant(holds: { _ in }, draw: { _, _ in .bool }),
        Variant(
          holds: { parts in parts.holds(AnyLambdaType.self) },
          draw: { source, byType in
            .fun(
              byType.draw(AnyLambdaType.self, from: source),
              byType.draw(AnyLambdaType.self, from: source))
          }),
      ])
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(AnyLambdaType.self)
  }
}

/// The terms as a person has them, drawn by hand as `@Arbitrary` would draw them.
private indirect enum AnyLambdaTerm: Arbitrary {
  case variable(UInt32)
  case bool(Bool)
  case abs(AnyLambdaType, AnyLambdaTerm)
  case app(AnyLambdaTerm, AnyLambdaTerm)

  var term: LambdaTerm {
    switch self {
    // One past an `Int32` is bound by nothing, as the most an `Int32` holds isn't either.
    case .variable(let number): .variable(Int32(clamping: number))
    case .bool(let isTrue): .bool(isTrue)
    case .abs(let from, let body): .abs(from.type, body.term)
    case .app(let function, let argument): .app(function.term, argument.term)
    }
  }

  static func arbitrary(from source: Source, byType: ByType) -> AnyLambdaTerm {
    byType.oneOf(AnyLambdaTerm.self, from: source, leaves + branches)
  }

  private static var leaves: [Variant<AnyLambdaTerm>] {
    [
      Variant(
        holds: { parts in parts.holds(UInt32.self) },
        draw: { source, byType in .variable(byType.draw(UInt32.self, from: source)) }),
      Variant(
        holds: { parts in parts.holds(Bool.self) },
        draw: { source, byType in .bool(byType.draw(Bool.self, from: source)) }),
    ]
  }

  private static var branches: [Variant<AnyLambdaTerm>] {
    [
      Variant(
        holds: { parts in
          parts.holds(AnyLambdaType.self)
          parts.holds(AnyLambdaTerm.self)
        },
        draw: { source, byType in
          .abs(
            byType.draw(AnyLambdaType.self, from: source),
            byType.draw(AnyLambdaTerm.self, from: source))
        }),
      Variant(
        holds: { parts in parts.holds(AnyLambdaTerm.self) },
        draw: { source, byType in
          .app(
            byType.draw(AnyLambdaTerm.self, from: source),
            byType.draw(AnyLambdaTerm.self, from: source))
        }),
    ]
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(UInt32.self)
    parts.holds(Bool.self)
    parts.holds(AnyLambdaType.self)
    parts.holds(AnyLambdaTerm.self)
  }
}

/// How many levels of functions a drawn type has at most, and how likely each goes on.
private let typeLevels = 3
private let typeGrows = 0.4

/// How many applications inside one another a drawn term has at most.
private let termLevels = 4

/// A type, each branch told how many levels are left.
private func validTypes() -> Recursive<LambdaType> {
  recursive(typeLevels) { levels, inner in
    domain { source in
      if levels == 0 || !source.flag(typeGrows) { return LambdaType.bool }
      let from = source.draw(inner(levels - 1))
      return .fun(from, source.draw(inner(levels - 1)))
    }
  }
}

/// What a term's top may be.
private enum LambdaTop: Equatable {
  case variable(Int32)
  case bool(Bool)
  case abs
  case app
}

/// What a branch of a term is told: the binders' types around it, the type to have, and how many
/// levels are left.
private struct LambdaAsk {
  var around: [LambdaType] = []
  let type: LambdaType
  let levels: Int

  /// What the body of an abstraction from `from` is told, its type `result`.
  func body(_ from: LambdaType, _ result: LambdaType) -> LambdaAsk {
    LambdaAsk(around: around + [from], type: result, levels: levels)
  }

  /// What a side of an application is told, its type `type`.
  func side(_ type: LambdaType) -> LambdaAsk {
    LambdaAsk(around: around, type: type, levels: levels - 1)
  }

  /// The tops the term may have, the simplest first.
  var tops: [LambdaTop] {
    let near = around.reversed().enumerated().filter { _, bound in bound == type }
    let vars = near.map { number, _ in LambdaTop.variable(Int32(number)) }
    let made: [LambdaTop] = type == .bool ? [.bool(false), .bool(true)] : [.abs]
    return vars + made + (levels > 0 ? [.app] : [])
  }
}

/// A term of `type`.
private func validTerms(_ type: LambdaType) -> Recursive<LambdaTerm> {
  recursive(LambdaAsk(type: type, levels: termLevels)) { ask, inner in
    domain { source in
      let tops = ask.tops
      let at = source.draw(integers(UInt.self).atMost(UInt(tops.count - 1)))
      switch (tops[Int(at)], ask.type) {
      case (.variable(let number), _): return LambdaTerm.variable(number)
      case (.bool(let isTrue), _): return .bool(isTrue)
      case (.abs, .fun(let from, let result)):
        return .abs(from, source.draw(inner(ask.body(from, result))))
      case (.abs, .bool): preconditionFailure("an abstraction is a function")
      case (.app, _):
        let from = source.draw(validTypes())
        let function = source.draw(inner(ask.side(.fun(from, ask.type))))
        return .app(function, source.draw(inner(ask.side(from))))
      }
    }
  }
}

/// Lambda terms drawn two ways, as a person would write them, and the choices that draw a given
/// one.
enum LambdaDraws {
  static func terms(_ way: TermWay) -> Made<LambdaTerm> {
    switch way {
    case .any: domain { source in source.draw(any(AnyLambdaTerm.self).map(\.term)) }
    case .valid:
      domain { source in
        let type = source.draw(validTypes())
        return source.draw(validTerms(type))
      }
    }
  }

  /// The choices that draw `term` by `way`, if any do: there's one run of them at most.
  static func choices(_ way: TermWay, of term: LambdaTerm) -> [Choice]? {
    guard let spelled = way == .any ? byType(term) : valid(term),
      let found = replayed(terms(way), readAs(spelled)), found.value == term
    else { return nil }
    return found.choices
  }

  private static func valid(_ term: LambdaTerm) -> [UInt64]? {
    guard let type = term.type(), let start = spelled(type, typeLevels),
      let rest = spelled(term, LambdaAsk(type: type, levels: termLevels))
    else { return nil }
    return start + rest
  }

  private static func byType(_ term: LambdaTerm) -> [UInt64] {
    switch term {
    case .variable(let number): [0, UInt64(number.magnitude)]
    case .bool(let isTrue): [1, isTrue ? 1 : 0]
    case .abs(let from, let body): [2] + byType(from) + byType(body)
    case .app(let function, let argument): [3] + byType(function) + byType(argument)
    }
  }

  private static func byType(_ type: LambdaType) -> [UInt64] {
    switch type {
    case .bool: [0]
    case .fun(let from, let result): [1] + byType(from) + byType(result)
    }
  }

  /// The choices that draw `type`, nil where it has more levels than are drawn.
  private static func spelled(_ type: LambdaType, _ levels: Int) -> [UInt64]? {
    guard case .fun(let from, let result) = type else {
      // At the last level there's no choice.
      return levels > 0 ? [0] : []
    }
    guard levels > 0, let first = spelled(from, levels - 1),
      let second = spelled(result, levels - 1)
    else { return nil }
    return [1] + first + second
  }

  private static func top(of term: LambdaTerm) -> LambdaTop {
    switch term {
    case .variable(let number): .variable(number)
    case .bool(let isTrue): .bool(isTrue)
    case .abs: .abs
    case .app: .app
    }
  }

  /// The choices that draw `term` where `ask` is asked for, nil where it has more levels than are
  /// drawn.
  private static func spelled(_ term: LambdaTerm, _ ask: LambdaAsk) -> [UInt64]? {
    guard let at = ask.tops.firstIndex(of: top(of: term)) else { return nil }
    let start = [UInt64(at)]
    switch (term, ask.type) {
    case (.abs(let from, let body), .fun(_, let result)):
      return spelled(body, ask.body(from, result)).map { rest in start + rest }
    case (.app(let function, let argument), _):
      guard let from = argument.type(in: ask.around), let type = spelled(from, typeLevels),
        let first = spelled(function, ask.side(.fun(from, ask.type))),
        let second = spelled(argument, ask.side(from))
      else { return nil }
      return start + type + first + second
    default: return start
    }
  }
}
