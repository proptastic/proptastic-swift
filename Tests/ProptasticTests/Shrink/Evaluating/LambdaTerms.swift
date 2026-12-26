@testable import Proptastic

/// A type of the simply typed lambda calculus with booleans.
indirect enum LambdaType: Hashable, Sendable {
  case bool
  case fun(LambdaType, LambdaType)

  var size: Int {
    switch self {
    case .bool: 0
    case .fun(let from, let result): 1 + from.size + result.size
    }
  }
}

/// A term of the simply typed lambda calculus with booleans, its variables counted from the
/// nearest binder.
indirect enum LambdaTerm: Hashable, Sendable {
  /// How many binders are between it and its own: below 0 only where a bug made it so.
  case variable(Int32)
  case bool(Bool)
  case abs(LambdaType, LambdaTerm)
  case app(LambdaTerm, LambdaTerm)

  /// 1 for each part that has parts, and each number, as a tree's size.
  var size: Int {
    switch self {
    case .variable(let number): 1 + Int(number.magnitude)
    case .bool(let isTrue): isTrue ? 2 : 1
    case .abs(let from, let body): 1 + from.size + body.size
    case .app(let function, let argument): 1 + function.size + argument.size
    }
  }

  /// Its type where `around` are the types of the binders around it, the nearest last.
  func type(in around: [LambdaType] = []) -> LambdaType? {
    switch self {
    case .variable(let number):
      let at = around.count - 1 - Int(number)
      return around.indices.contains(at) ? around[at] : nil
    case .bool: return .bool
    case .abs(let from, let body):
      return body.type(in: around + [from]).map { result in .fun(from, result) }
    case .app(let function, let argument):
      guard case .fun(let from, let result) = function.type(in: around),
        argument.type(in: around) == from
      else { return nil }
      return result
    }
  }
}

/// How a term reduces, from textbook definitions, with a bug planted: each is worked out from its
/// name and the answer the paper prints.
struct LambdaReduction {
  let bug: String

  /// `term` with each variable bound `from` binders out or further moved `amount` more.
  func shift(_ term: LambdaTerm, from: Int32, by amount: Int32) -> LambdaTerm {
    switch term {
    case .variable(let number):
      return .variable(stays(number, from) ? number : number + amount)
    case .bool: return term
    case .abs(let type, let body):
      let within = bug == "shift_abs_no_incr" ? from : from + 1
      return .abs(type, shift(body, from: within, by: amount))
    case .app(let function, let argument):
      return .app(
        shift(function, from: from, by: amount), shift(argument, from: from, by: amount))
    }
  }

  private func stays(_ number: Int32, _ from: Int32) -> Bool {
    switch bug {
    case "shift_var_none": true
    case "shift_var_all": false
    case "shift_var_leq": number <= from
    default: number < from
    }
  }

  /// `term` with `replacement` in place of the variable `at`.
  private func subst(_ term: LambdaTerm, _ at: Int32, _ replacement: LambdaTerm) -> LambdaTerm {
    switch term {
    case .variable(let number): return isReplaced(number, at) ? replacement : term
    case .bool: return term
    case .abs(let type, let body):
      let shifted =
        bug == "subst_abs_no_shift" ? replacement : shift(replacement, from: 0, by: 1)
      return .abs(type, subst(body, bug == "subst_abs_no_incr" ? at : at + 1, shifted))
    case .app(let function, let argument):
      return .app(subst(function, at, replacement), subst(argument, at, replacement))
    }
  }

  private func isReplaced(_ number: Int32, _ at: Int32) -> Bool {
    switch bug {
    case "subst_var_all": true
    case "subst_var_none": false
    default: number == at
    }
  }

  /// An abstraction's `body` given `argument`: moved in under the binder, put in, and the whole
  /// moved back out, as the binder goes.
  private func applied(_ body: LambdaTerm, to argument: LambdaTerm) -> LambdaTerm {
    // Neither move: the printed answer passes where only the first is left out.
    if bug == "substTop_no_shift" { return subst(body, 0, argument) }
    let put = subst(body, 0, shift(argument, from: 0, by: 1))
    return bug == "substTop_no_shift_back" ? put : shift(put, from: 0, by: -1)
  }

  /// One step: the leftmost, outermost application of an abstraction, under binders too, as the
  /// printed answers need; nil where there's none.
  func step(_ term: LambdaTerm) -> LambdaTerm? {
    switch term {
    case .variable, .bool: return nil
    case .abs(let type, let body): return step(body).map { next in .abs(type, next) }
    case .app(.abs(_, let body), let argument): return applied(body, to: argument)
    case .app(let function, let argument):
      if let next = step(function) { return .app(next, argument) }
      return step(argument).map { next in .app(function, next) }
    }
  }
}

/// How far a property that reduces a term goes.
enum Reducing {
  /// The most steps `MultiPreserve` takes.
  private static let mostSteps = 40
  /// The largest term it takes another step from: a step can double a term.
  private static let largest = 1_000

  /// `term` after as many steps as `property` takes: one, or as many as there are.
  static func reduced<Term>(
    _ term: Term, _ property: String, size: (Term) -> Int, step: (Term) -> Term?
  ) -> Term {
    var reduced = term
    for _ in 0..<(property == "SinglePreserve" ? 1 : mostSteps) {
      guard size(reduced) <= largest, let next = step(reduced) else { break }
      reduced = next
    }
    return reduced
  }
}

/// The simply typed lambda calculus: reducing a term keeps its type.
struct LambdaCalculus: Benchmark {
  let name = "stlc"
  let everyday = 1
  let everydayTries = 20_000

  func tasks() throws -> [PlantedBug<LambdaTerm>] {
    try PlantedBug.table("stlc.txt", LambdaTerm.init(reading:))
  }

  func inputs(_ way: TermWay, _ task: PlantedBug<LambdaTerm>) -> Made<LambdaTerm> {
    LambdaDraws.terms(way)
  }

  func choices(
    _ way: TermWay, _ task: PlantedBug<LambdaTerm>, of term: LambdaTerm
  ) -> [Choice]? {
    LambdaDraws.choices(way, of: term)
  }

  func valid(_ task: PlantedBug<LambdaTerm>, _ term: LambdaTerm) -> Bool {
    term.type() != nil
  }

  func holds(_ task: PlantedBug<LambdaTerm>, _ term: LambdaTerm) -> Bool {
    let reduction = LambdaReduction(bug: task.bug)
    let reduced = Reducing.reduced(term, task.property, size: \.size, step: reduction.step)
    return reduced.type() == term.type()
  }

  func size(_ term: LambdaTerm) -> Int { term.size }

  func failures(
    _ task: PlantedBug<LambdaTerm>, ofSize size: Int, _ known: LambdaShelf
  ) -> [LambdaTerm] {
    known.terms(size).filter { term in fails(task, term) }
  }
}

/// Every term of each size under each number of binders, kept, as larger ones hold them.
final class LambdaShelf: Shelf {
  private struct Place: Hashable {
    let binders: Int32
    let size: Int
  }

  private var kept: [Place: [LambdaTerm]] = [:]

  func terms(_ size: Int, under binders: Int32 = 0) -> [LambdaTerm] {
    let place = Place(binders: binders, size: size)
    if let known = kept[place] { return known }
    let leaves = (0..<binders).map(LambdaTerm.variable) + [.bool(false), .bool(true)]
    var terms = leaves.filter { term in term.size == size }
    for part in 0..<size {
      let bodies = self.terms(size - 1 - part, under: binders + 1)
      for from in Self.types(part) { terms += bodies.map { body in .abs(from, body) } }
      let arguments = self.terms(size - 1 - part, under: binders)
      for function in self.terms(part, under: binders) {
        terms += arguments.map { argument in .app(function, argument) }
      }
    }
    kept[place] = terms
    return terms
  }

  /// Every type of `size`.
  private static func types(_ size: Int) -> [LambdaType] {
    if size == 0 { return [.bool] }
    return (0..<size).flatMap { part in
      let results = types(size - 1 - part)
      return types(part).flatMap { from in results.map { result in LambdaType.fun(from, result) } }
    }
  }
}

extension LambdaType: TreeLabelled {
  func label(_ all: inout LabelTree) {
    switch self {
    case .bool: all.word("TBool")
    case .fun(let from, let result): all.word("TFun", from, result)
    }
  }
}

extension LambdaTerm: TreeLabelled {
  func label(_ all: inout LabelTree) {
    switch self {
    case .variable(let number): all.word("Var", number)
    case .bool(let isTrue): all.word("Bool", Int32(isTrue ? 1 : 0))
    case .abs(let from, let body): all.word("Abs", from, body)
    case .app(let function, let argument): all.word("App", function, argument)
    }
  }
}

/// As the paper prints one: `(TFun (TBool) (TBool))`.
extension LambdaType: CustomStringConvertible {
  var description: String {
    switch self {
    case .bool: "(TBool)"
    case .fun(let from, let result): "(TFun \(from) \(result))"
    }
  }

  init(_ words: inout AnswerWords) throws {
    switch try words.next() {
    case "TBool": self = .bool
    case "TFun": self = .fun(try LambdaType(&words), try LambdaType(&words))
    default: throw words.unreadable
    }
  }
}

/// As the paper prints one: `(App (Abs (TBool) (Var 0)) (Bool #f))`.
extension LambdaTerm: CustomStringConvertible {
  var description: String {
    switch self {
    case .variable(let number): "(Var \(number))"
    case .bool(let isTrue): "(Bool #\(isTrue ? "t" : "f"))"
    case .abs(let from, let body): "(Abs \(from) \(body))"
    case .app(let function, let argument): "(App \(function) \(argument))"
    }
  }

  /// The term the paper prints as `text`.
  init(reading text: String) throws {
    self = try AnswerWords.whole(text) { words in try LambdaTerm(&words) }
  }

  private init(_ words: inout AnswerWords) throws {
    switch try words.next() {
    case "Var": self = .variable(try words.number())
    case "Bool": self = .bool(try words.next() == "#t")
    case "Abs": self = .abs(try LambdaType(&words), try LambdaTerm(&words))
    case "App": self = .app(try LambdaTerm(&words), try LambdaTerm(&words))
    default: throw words.unreadable
    }
  }
}
