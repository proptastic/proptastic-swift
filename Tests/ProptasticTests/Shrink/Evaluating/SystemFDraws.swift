import Testing

@testable import Proptastic

/// How many levels a drawn type has below its top at most.
private let typeLevels = 2

/// How many levels a drawn term has at most, counting applications, and abstractions where any
/// term will do: a function's own are as many as its type has.
private let termLevels = 5

/// What a type's top may be.
private enum TypeTop: Equatable {
  case top
  case variable(Int32)
  case arr
  case all
}

/// What a branch of a type is told: how many binders are around it, all of whose variables it may
/// use, and how many levels are left.
private struct TypeAsk {
  let binders: Int
  var levels = typeLevels

  /// What a branch is told, under `more` binders more.
  func below(_ more: Int = 0) -> TypeAsk {
    TypeAsk(binders: binders + more, levels: levels - 1)
  }

  var tops: [TypeTop] {
    let vars = (0..<binders).map { number in TypeTop.variable(Int32(number)) }
    return [.top] + vars + (levels > 0 ? [.arr, .all] : [])
  }

  func pick(_ source: Source) -> TypeTop { source.pick(tops) }

  /// A type whose variables are all among the binders around it.
  var types: Recursive<SystemFType> {
    recursive(self) { ask, inner in
      domain { source in
        switch ask.pick(source) {
        case .top: return SystemFType.top
        case .variable(let number): return .variable(number)
        case .arr:
          let from = source.draw(inner(ask.below()))
          return .arr(from, source.draw(inner(ask.below())))
        case .all:
          let bound = source.draw(inner(ask.below()))
          return .all(bound, source.draw(inner(ask.below(1))))
        }
      }
    }
  }
}

extension Source {
  /// One of `options`, the simplest first: no choice where there's one.
  fileprivate func pick<Option>(_ options: [Option]) -> Option {
    if options.count == 1 { return options[0] }
    return options[Int(draw(integers(UInt.self).atMost(UInt(options.count - 1))))]
  }
}

extension SystemFScope {
  fileprivate var types: Recursive<SystemFType> { TypeAsk(binders: bounds.count).types }

  /// A type to ask for a term of: the widest in place of one that no term has, as nothing makes a
  /// term of a type variable's type but another variable.
  fileprivate func wantedType(_ source: Source) -> SystemFType {
    let type = source.draw(types)
    return hasTerm(type) ? type : .top
  }

  /// Whether abstractions around a variable, if that, make a term of a type below `type`.
  fileprivate func hasTerm(_ type: SystemFType) -> Bool {
    vars.contains { variable in isBelow(variable, type) } || canAbstract(type)
  }

  /// Whether an abstraction can have a type below `type`: what it holds needs a term too.
  fileprivate func canAbstract(_ type: SystemFType) -> Bool {
    switch type {
    case .top: true
    case .variable: false
    case .arr(let from, let result): with(variable: from).hasTerm(result)
    case .all(let bound, let body): with(bound: bound).hasTerm(body)
    }
  }

  /// The types of a function that gives `type` when applied to the type `argument`: its bound the
  /// widest or the argument itself, and its result `type`, or `type` with its variable wherever
  /// the argument is; only those that have a term, as the first does where `type` has one.
  fileprivate func functions(_ argument: SystemFType, giving type: SystemFType) -> [SystemFType] {
    let shifted = SystemFReduction(bug: "").shift(type)
    let hidden = hiding(argument, in: type, under: 0)
    let bodies = shifted == hidden ? [shifted] : [shifted, hidden]
    let bounds: [SystemFType] = argument == .top ? [.top] : [.top, argument]
    return bounds.flatMap { bound in bodies.map { body in .all(bound, body) } }.filter(hasTerm)
  }
}

/// `type` under one more binder, `under` binders further out, whose variable is wherever
/// `argument` was.
private func hiding(
  _ argument: SystemFType, in type: SystemFType, under: Int32
) -> SystemFType {
  let deep = (0..<under).reduce(argument) { type, _ in SystemFReduction(bug: "").shift(type) }
  if type == deep { return .variable(under) }
  switch type {
  case .top: return .top
  case .variable(let number): return .variable(number >= under ? number + 1 : number)
  case .arr(let from, let result):
    return .arr(
      hiding(argument, in: from, under: under), hiding(argument, in: result, under: under))
  case .all(let bound, let body):
    return .all(
      hiding(argument, in: bound, under: under), hiding(argument, in: body, under: under + 1))
  }
}

/// What a term's top may be.
private enum TermTop: Equatable {
  case variable(Int32)
  case abs
  case typeAbs
  case app
  case typeApp

  init(of term: SystemFTerm) {
    switch term {
    case .variable(let number): self = .variable(number)
    case .abs: self = .abs
    case .typeAbs: self = .typeAbs
    case .app: self = .app
    case .typeApp: self = .typeApp
    }
  }
}

/// What a branch of a term is told: the binders around it, the type to be below, which has a
/// term, and how many levels are left.
private struct TermAsk {
  let scope: SystemFScope
  let type: SystemFType
  var levels = termLevels

  /// A term asked for in `scope`, below `type`, as many levels left.
  func within(_ scope: SystemFScope, _ type: SystemFType) -> TermAsk {
    TermAsk(scope: scope, type: type, levels: levels)
  }

  /// A term asked for in `scope`, here unless said, below `type`, one level less left.
  func below(_ type: SystemFType, _ scope: SystemFScope? = nil) -> TermAsk {
    TermAsk(scope: scope ?? self.scope, type: type, levels: max(levels - 1, 0))
  }

  /// The tops the term may have, the simplest first: there is one, as `hasTerm` says of the type.
  var tops: [TermTop] {
    let near = scope.vars.reversed().enumerated()
    let vars = near.filter { _, variable in scope.isBelow(variable, type) }
      .map { number, _ in TermTop.variable(Int32(number)) }
    return vars + abstractions(noVariable: vars.isEmpty) + (levels > 0 ? [.app, .typeApp] : [])
  }

  private func abstractions(noVariable: Bool) -> [TermTop] {
    switch type {
    // The way out where there's no variable yet.
    case .top where levels == 0: noVariable ? [.abs] : []
    case .top: [.abs, .typeAbs]
    case .arr: scope.canAbstract(type) ? [.abs] : []
    case .all: scope.canAbstract(type) ? [.typeAbs] : []
    case .variable: []
    }
  }

  /// A term of a type below the one asked for.
  var terms: Recursive<SystemFTerm> {
    recursive(self) { ask, inner in
      domain { source in
        TermDraw(ask: ask, source: source, inner: { next in source.draw(inner(next)) }).term
      }
    }
  }
}

/// A term being drawn from `source` as `ask` asks, each branch by `inner`.
private struct TermDraw {
  let ask: TermAsk
  let source: Source
  let inner: (TermAsk) -> SystemFTerm

  var term: SystemFTerm {
    switch source.pick(ask.tops) {
    case .variable(let number): .variable(number)
    case .abs: abstraction
    case .typeAbs: typeAbstraction
    case .app: application
    case .typeApp: typeApplication
    }
  }

  private var abstraction: SystemFTerm {
    if case .arr(let from, let result) = ask.type {
      return .abs(from, inner(ask.within(ask.scope.with(variable: from), result)))
    }
    let from = source.draw(ask.scope.types)
    return .abs(from, inner(ask.below(.top, ask.scope.with(variable: from))))
  }

  private var typeAbstraction: SystemFTerm {
    if case .all(let bound, let result) = ask.type {
      return .typeAbs(bound, inner(ask.within(ask.scope.with(bound: bound), result)))
    }
    let bound = source.draw(ask.scope.types)
    return .typeAbs(bound, inner(ask.below(.top, ask.scope.with(bound: bound))))
  }

  private var application: SystemFTerm {
    let from = ask.scope.wantedType(source)
    let function = inner(ask.below(.arr(from, ask.type)))
    return .app(function, inner(ask.below(from)))
  }

  private var typeApplication: SystemFTerm {
    let argument = source.draw(ask.scope.types)
    let function = source.pick(ask.scope.functions(argument, giving: ask.type))
    return .typeApp(inner(ask.below(function)), argument)
  }
}

/// System F terms drawn two ways, as a person would write them, and the simplest choices that
/// draw a given one.
enum SystemFDraws {
  static func terms(_ way: TermWay) -> Made<SystemFTerm> {
    switch way {
    case .any: domain { source in source.draw(any(AnySystemFTerm.self).map(\.term)) }
    case .valid:
      domain { source in
        let scope = SystemFScope()
        let type = scope.wantedType(source)
        return source.draw(TermAsk(scope: scope, type: type).terms)
      }
    }
  }

  /// The simplest choices that draw `term` by `way`, if any do.
  static func choices(_ way: TermWay, of term: SystemFTerm) -> [Choice]? {
    guard let spelled = way == .any ? byType(term) : SystemFSpeller().closed(term),
      let found = replayed(terms(way), readAs(spelled)), found.value == term
    else { return nil }
    return found.choices
  }

  private static func byType(_ term: SystemFTerm) -> [UInt64] {
    switch term {
    case .variable(let number): [0, UInt64(number.magnitude)]
    case .abs(let type, let body): [1] + byType(type) + byType(body)
    case .app(let function, let argument): [2] + byType(function) + byType(argument)
    case .typeAbs(let bound, let body): [3] + byType(bound) + byType(body)
    case .typeApp(let function, let type): [4] + byType(function) + byType(type)
    }
  }

  private static func byType(_ type: SystemFType) -> [UInt64] {
    switch type {
    case .top: [0]
    case .variable(let number): [1, UInt64(number.magnitude)]
    case .arr(let one, let other): [2] + byType(one) + byType(other)
    case .all(let one, let other): [3] + byType(one) + byType(other)
    }
  }
}

/// The simplest of `ways`, as the shrinker orders choices; nil where there's none.
private func simplest(_ ways: [[UInt64]]) -> [UInt64]? {
  ways.min { one, other in
    one.count < other.count || one.count == other.count && one.lexicographicallyPrecedes(other)
  }
}

/// The choice that picks `one` of `options`, or nil where it isn't among them.
private func picked<Option: Equatable>(_ options: [Option], _ one: Option) -> [UInt64]? {
  options.firstIndex(of: one).map { at in options.count == 1 ? [] : [UInt64(at)] }
}

extension TypeAsk {
  /// The choices that draw `type`, or nil where it has more levels than are drawn.
  func spelled(_ type: SystemFType) -> [UInt64]? {
    switch type {
    case .top: return picked(tops, .top)
    case .variable(let number): return picked(tops, .variable(number))
    case .arr(let from, let result): return spelled(.arr, (from, result), under: 0)
    case .all(let bound, let body): return spelled(.all, (bound, body), under: 1)
    }
  }

  /// The choices that draw a type with the top `top` over `parts`, the second under `under`
  /// binders more.
  private func spelled(
    _ top: TypeTop, _ parts: (SystemFType, SystemFType), under: Int
  ) -> [UInt64]? {
    guard let start = picked(tops, top), let one = below().spelled(parts.0),
      let other = below(under).spelled(parts.1)
    else { return nil }
    return start + one + other
  }
}

/// Spells a term under every type it can be drawn at, as one term has several.
private struct SystemFSpeller {
  private let shelf = SystemFShelf()

  /// Every type up to `size` that has a term in `scope`.
  private func types(_ size: Int, in scope: SystemFScope) -> [SystemFType] {
    (0...size).flatMap { size in shelf.types(size, under: Int32(scope.bounds.count)) }
      .filter(scope.hasTerm)
  }

  /// The simplest choices that draw `term`, with nothing around it, and the type asked for before
  /// it.
  func closed(_ term: SystemFTerm) -> [UInt64]? {
    let scope = SystemFScope()
    guard let least = scope.type(of: term) else { return nil }
    return simplest(
      types(least.size, in: scope).compactMap { type in
        guard let start = TypeAsk(binders: 0).spelled(type),
          let rest = spelled(term, TermAsk(scope: scope, type: type))
        else { return nil }
        return start + rest
      })
  }

  /// The simplest choices that draw `term` where `ask` is asked for.
  private func spelled(_ term: SystemFTerm, _ ask: TermAsk) -> [UInt64]? {
    guard let least = ask.scope.type(of: term), ask.scope.isBelow(least, ask.type),
      let start = picked(ask.tops, TermTop(of: term)), let rest = parts(term, ask)
    else { return nil }
    return start + rest
  }

  /// The choices that draw what `term`'s top is over.
  private func parts(_ term: SystemFTerm, _ ask: TermAsk) -> [UInt64]? {
    switch term {
    case .variable: return []
    case .abs(let from, let body):
      let within = ask.scope.with(variable: from)
      guard case .arr(let asked, let result) = ask.type else {
        return abstraction(from, body, ask.below(.top, within), in: ask.scope)
      }
      return from == asked ? spelled(body, ask.within(within, result)) : nil
    case .typeAbs(let bound, let body):
      let within = ask.scope.with(bound: bound)
      guard case .all(let asked, let result) = ask.type else {
        return abstraction(bound, body, ask.below(.top, within), in: ask.scope)
      }
      return bound == asked ? spelled(body, ask.within(within, result)) : nil
    case .app(let function, let argument): return applied(function, argument, ask)
    case .typeApp(let function, let argument): return applied(function, to: argument, ask)
    }
  }

  /// The choices that draw an abstraction's own `type` in `scope`, then its body as `ask` asks.
  private func abstraction(
    _ type: SystemFType, _ body: SystemFTerm, _ ask: TermAsk, in scope: SystemFScope
  ) -> [UInt64]? {
    guard let start = TypeAsk(binders: scope.bounds.count).spelled(type),
      let rest = spelled(body, ask)
    else { return nil }
    return start + rest
  }

  /// The simplest choices that draw `function` and `argument`, and the type asked of the argument
  /// before them, which is any between its own and the one the function takes.
  private func applied(
    _ function: SystemFTerm, _ argument: SystemFTerm, _ ask: TermAsk
  ) -> [UInt64]? {
    let scope = ask.scope
    guard case .arr(let from, _) = scope.type(of: function).flatMap(scope.exposed) else {
      return nil
    }
    let ways = types(from.size, in: scope).compactMap { from -> [UInt64]? in
      guard let start = TypeAsk(binders: scope.bounds.count).spelled(from),
        let first = spelled(function, ask.below(.arr(from, ask.type))),
        let second = spelled(argument, ask.below(from))
      else { return nil }
      return start + first + second
    }
    return simplest(ways)
  }

  /// The simplest choices that draw `argument`, the type `function` is applied to, and `function`.
  private func applied(
    _ function: SystemFTerm, to argument: SystemFType, _ ask: TermAsk
  ) -> [UInt64]? {
    guard let start = TypeAsk(binders: ask.scope.bounds.count).spelled(argument) else {
      return nil
    }
    let wholes = ask.scope.functions(argument, giving: ask.type)
    let ways = wholes.compactMap { whole -> [UInt64]? in
      guard let pick = picked(wholes, whole), let rest = spelled(function, ask.below(whole))
      else { return nil }
      return start + pick + rest
    }
    return simplest(ways)
  }
}

@Suite struct SystemFDrawsTests {
  @Test func aFunctionAppliedToItsArgumentGivesTheTypeAskedFor() {
    let shelf = SystemFShelf()
    let scope = SystemFScope().with(bound: .top)
    for type in (0...3).flatMap({ size in shelf.types(size, under: 1) }) {
      for argument in shelf.types(1, under: 1) {
        for function in scope.functions(argument, giving: type) {
          guard case .all(_, let body) = function else {
            Issue.record("\(function)")
            continue
          }
          let given = SystemFReduction(bug: "").subst(body, 0, argument)
          #expect(given == type, "\(function) \(argument)")
        }
      }
    }
  }
}
