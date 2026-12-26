@testable import Proptastic

/// System F with subtyping: reducing a term leaves it a type below its own.
struct SystemF: Benchmark {
  let name = "fsub"
  let everyday = 2

  func tasks() throws -> [PlantedBug<SystemFTerm>] {
    try PlantedBug.table("fsub.txt", SystemFTerm.init(reading:))
  }

  func inputs(_ way: TermWay, _ task: PlantedBug<SystemFTerm>) -> Made<SystemFTerm> {
    SystemFDraws.terms(way)
  }

  func choices(
    _ way: TermWay, _ task: PlantedBug<SystemFTerm>, of term: SystemFTerm
  ) -> [Choice]? {
    SystemFDraws.choices(way, of: term)
  }

  /// Whether the program, its bug planted, finds a type for `term`.
  func valid(_ task: PlantedBug<SystemFTerm>, _ term: SystemFTerm) -> Bool {
    SystemFScope(bug: task.bug).type(of: term) != nil
  }

  func holds(_ task: PlantedBug<SystemFTerm>, _ term: SystemFTerm) -> Bool {
    let reduction = SystemFReduction(bug: task.bug)
    let reduced = Reducing.reduced(term, task.property, size: \.size, step: reduction.step)
    let scope = SystemFScope(bug: task.bug)
    guard let after = scope.type(of: reduced), let before = scope.type(of: term) else {
      return false
    }
    return scope.isBelow(after, before)
  }

  func size(_ term: SystemFTerm) -> Int { term.size }

  func failures(
    _ task: PlantedBug<SystemFTerm>, ofSize size: Int, _ known: SystemFShelf
  ) -> [SystemFTerm] {
    known.terms(size).filter { term in fails(task, term) }
  }

  func ours(_ task: PlantedBug<SystemFTerm>) throws -> [SystemFTerm] {
    try task.listed(in: "fsub-ties.txt", SystemFTerm.init(reading:))
  }
}

/// Every type and term of each size under each number of binders, kept, as larger ones hold them.
final class SystemFShelf: Shelf {
  private struct Place: Hashable {
    var types: Int32
    var vars: Int32 = 0
    let size: Int
  }

  private var types: [Place: [SystemFType]] = [:]
  private var terms: [Place: [SystemFTerm]] = [:]

  func types(_ size: Int, under binders: Int32) -> [SystemFType] {
    let place = Place(types: binders, size: size)
    if let known = types[place] { return known }
    let leaves = (0..<binders).map(SystemFType.variable) + [.top]
    var all = leaves.filter { type in type.size == size }
    for part in 0..<size {
      let (ones, rest) = (types(part, under: binders), size - 1 - part)
      let (results, bodies) = (types(rest, under: binders), types(rest, under: binders + 1))
      all += pairs(ones, results, SystemFType.arr)
      all += pairs(ones, bodies, SystemFType.all)
    }
    types[place] = all
    return all
  }

  /// Every closed term of `size`, but for those `made` leaves out.
  func terms(_ size: Int) -> [SystemFTerm] {
    terms(Place(types: 0, vars: 0, size: size))
  }

  private func terms(_ place: Place) -> [SystemFTerm] {
    if let known = terms[place] { return known }
    let vars = (0..<place.vars).map(SystemFTerm.variable)
    var all = vars.filter { term in term.size == place.size }
    for part in 0..<place.size { all += made(place, part) }
    terms[place] = all
    return all
  }

  /// The terms at `place` with a first part of size `part`: all but the ones that apply a term
  /// abstraction to a type or a type abstraction to a term, which never have a type.
  private func made(_ place: Place, _ part: Int) -> [SystemFTerm] {
    let (tys, vars, rest) = (place.types, place.vars, place.size - 1 - part)
    let types = types(part, under: tys)
    let functions = terms(Place(types: tys, vars: vars, size: rest))
    let toTypes = functions.filter { term in
      if case .abs = term { false } else { true }
    }
    let toTerms = functions.filter { term in
      if case .typeAbs = term { false } else { true }
    }
    return pairs(types, terms(Place(types: tys, vars: vars + 1, size: rest)), SystemFTerm.abs)
      + pairs(types, terms(Place(types: tys + 1, vars: vars, size: rest)), SystemFTerm.typeAbs)
      + pairs(toTypes, types, SystemFTerm.typeApp)
      + pairs(toTerms, terms(Place(types: tys, vars: vars, size: part)), SystemFTerm.app)
  }
}

/// What `make` makes of each of `ones` with each of `others`.
private func pairs<One, Other, Made>(
  _ ones: [One], _ others: [Other], _ make: (One, Other) -> Made
) -> [Made] {
  ones.flatMap { one in others.map { other in make(one, other) } }
}

extension SystemFType: TreeLabelled {
  func label(_ all: inout LabelTree) {
    switch self {
    case .top: all.word("Top")
    case .variable(let number): all.word("TVar", number)
    case .arr(let one, let other): all.word("Arr", one, other)
    case .all(let one, let other): all.word("All", one, other)
    }
  }
}

extension SystemFTerm: TreeLabelled {
  func label(_ all: inout LabelTree) {
    switch self {
    case .variable(let number): all.word("Var", number)
    case .abs(let type, let body): all.word("Abs", type, body)
    case .app(let function, let argument): all.word("App", function, argument)
    case .typeAbs(let bound, let body): all.word("TAbs", bound, body)
    case .typeApp(let function, let type): all.word("TApp", function, type)
    }
  }
}

/// As the paper prints one: `(All Top (TVar 0))`.
extension SystemFType: CustomStringConvertible {
  var description: String {
    switch self {
    case .top: "Top"
    case .variable(let number): "(TVar \(number))"
    case .arr(let from, let result): "(Arr \(from) \(result))"
    case .all(let bound, let body): "(All \(bound) \(body))"
    }
  }

  init(_ words: inout AnswerWords) throws {
    switch try words.next() {
    case "Top": self = .top
    case "TVar": self = .variable(try words.number())
    case "Arr": self = .arr(try SystemFType(&words), try SystemFType(&words))
    case "All": self = .all(try SystemFType(&words), try SystemFType(&words))
    default: throw words.unreadable
    }
  }
}

/// As the paper prints one: `(TApp (TAbs Top (Abs (TVar 0) (Var 0))) Top)`.
extension SystemFTerm: CustomStringConvertible {
  var description: String {
    switch self {
    case .variable(let number): "(Var \(number))"
    case .abs(let type, let body): "(Abs \(type) \(body))"
    case .app(let function, let argument): "(App \(function) \(argument))"
    case .typeAbs(let bound, let body): "(TAbs \(bound) \(body))"
    case .typeApp(let function, let type): "(TApp \(function) \(type))"
    }
  }

  /// The term the paper prints as `text`.
  init(reading text: String) throws {
    self = try AnswerWords.whole(text) { words in try SystemFTerm(&words) }
  }

  private init(_ words: inout AnswerWords) throws {
    switch try words.next() {
    case "Var": self = .variable(try words.number())
    case "Abs": self = .abs(try SystemFType(&words), try SystemFTerm(&words))
    case "App": self = .app(try SystemFTerm(&words), try SystemFTerm(&words))
    case "TAbs": self = .typeAbs(try SystemFType(&words), try SystemFTerm(&words))
    case "TApp": self = .typeApp(try SystemFTerm(&words), try SystemFType(&words))
    default: throw words.unreadable
    }
  }
}
