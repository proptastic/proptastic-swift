/// A type of System F with subtyping.
indirect enum SystemFType: Hashable, Sendable {
  case top
  /// How many type binders are between it and its own: below 0 only where a bug made it so.
  case variable(Int32)
  case arr(SystemFType, SystemFType)
  /// A bound, and a type under a variable that has it.
  case all(SystemFType, SystemFType)

  var size: Int {
    switch self {
    case .top: 0
    case .variable(let number): 1 + Int(number.magnitude)
    case .arr(let one, let other), .all(let one, let other): 1 + one.size + other.size
    }
  }

  var isVariable: Bool {
    if case .variable = self { return true }
    return false
  }

  /// Whether each of its variables is bound by one of the `binders` around it, or in it.
  func isClosed(_ binders: Int) -> Bool {
    switch self {
    case .top: true
    case .variable(let number): (0..<binders).contains(Int(number))
    case .arr(let from, let result): from.isClosed(binders) && result.isClosed(binders)
    case .all(let bound, let body): bound.isClosed(binders) && body.isClosed(binders + 1)
    }
  }
}

/// A term of System F with subtyping, its type variables and its term variables counted apart,
/// each from the nearest binder of its kind.
indirect enum SystemFTerm: Hashable, Sendable {
  /// How many term binders are between it and its own.
  case variable(Int32)
  case abs(SystemFType, SystemFTerm)
  case app(SystemFTerm, SystemFTerm)
  case typeAbs(SystemFType, SystemFTerm)
  case typeApp(SystemFTerm, SystemFType)

  /// 1 for each part that has parts, and each number, as a tree's size.
  var size: Int {
    switch self {
    case .variable(let number): 1 + Int(number.magnitude)
    case .abs(let type, let term), .typeAbs(let type, let term), .typeApp(let term, let type):
      1 + type.size + term.size
    case .app(let function, let argument): 1 + function.size + argument.size
    }
  }
}

/// How a term reduces, from textbook definitions, with a bug planted: each is worked out from its
/// name and the answer the paper prints. Finding a term's type moves and replaces type variables
/// too, so a bug there is in the types as well: some printed answers fail only then.
struct SystemFReduction: Sendable {
  let bug: String

  /// `type` with each variable bound `from` type binders out or further moved one more.
  func shift(_ type: SystemFType, from: Int32 = 0) -> SystemFType {
    switch type {
    case .top: return type
    case .variable(let number):
      return .variable(isMoved(number, from, "tshift_tvar") ? number + 1 : number)
    case .arr(let one, let other):
      return .arr(shift(one, from: from), shift(other, from: from))
    case .all(let bound, let body):
      let within = bug == "tshift_all_no_incr" ? from : from + 1
      return .all(shift(bound, from: from), shift(body, from: within))
    }
  }

  /// Whether a shift moves the variable `number`, its bugs planted in the one named `shift`.
  private func isMoved(_ number: Int32, _ from: Int32, _ shift: String) -> Bool {
    if bug == shift + "_all" { return true }
    return bug != shift + "_no_incr" && number >= from
  }

  /// `type` with `replacement` in place of the variable `at`, whose binder goes.
  func subst(_ type: SystemFType, _ at: Int32, _ replacement: SystemFType) -> SystemFType {
    switch type {
    case .top: return type
    case .variable(at): return replacement
    case .variable(let number): return .variable(isLowered(number, at) ? number - 1 : number)
    case .arr(let one, let other):
      return .arr(subst(one, at, replacement), subst(other, at, replacement))
    case .all(let bound, let body):
      let within = bug == "tsubst_all_no_tshift" ? replacement : shift(replacement)
      return .all(subst(bound, at, replacement), subst(body, at + 1, within))
    }
  }

  /// Whether replacing the type variable `at` lowers the variable `number`.
  private func isLowered(_ number: Int32, _ at: Int32) -> Bool {
    switch bug {
    case "tsubst_tvar_flip": number < at
    case "tsubst_tvar_no_shift": false
    case "tsubst_tvar_over_shift": true
    default: number > at
    }
  }

  /// `term` with each term variable bound `from` term binders out or further moved one more.
  private func shift(_ term: SystemFTerm, from: Int32 = 0) -> SystemFTerm {
    switch term {
    case .variable(let number):
      return .variable(isMoved(number, from, "shift_var") ? number + 1 : number)
    case .abs(let type, let body):
      return .abs(type, shift(body, from: bug == "shift_abs_no_incr" ? from : from + 1))
    case .app(let one, let other): return .app(shift(one, from: from), shift(other, from: from))
    case .typeAbs(let bound, let body): return .typeAbs(bound, shift(body, from: from))
    case .typeApp(let function, let type): return .typeApp(shift(function, from: from), type)
    }
  }

  /// `term` with each type variable bound `from` type binders out or further moved one more.
  private func shiftTypes(_ term: SystemFTerm, from: Int32 = 0) -> SystemFTerm {
    switch term {
    case .variable: return term
    case .abs(let type, let body):
      return .abs(shift(type, from: from), shiftTypes(body, from: from))
    case .app(let one, let other):
      return .app(shiftTypes(one, from: from), shiftTypes(other, from: from))
    case .typeAbs(let bound, let body):
      let within = bug == "shift_typ_tabs_no_incr" ? from : from + 1
      return .typeAbs(shift(bound, from: from), shiftTypes(body, from: within))
    case .typeApp(let function, let type):
      return .typeApp(shiftTypes(function, from: from), shift(type, from: from))
    }
  }

  /// `term` with `replacement` in place of the term variable `at`, whose binder goes.
  private func subst(
    _ term: SystemFTerm, _ at: Int32, _ replacement: SystemFTerm
  ) -> SystemFTerm {
    switch term {
    case .variable(at): return replacement
    case .variable(let number): return .variable(isDropped(number, at) ? number - 1 : number)
    case .abs(let type, let body):
      let shifted = bug == "subst_abs_no_shift" ? replacement : shift(replacement)
      return .abs(type, subst(body, bug == "subst_abs_no_incr" ? at : at + 1, shifted))
    case .app(let one, let other):
      return .app(subst(one, at, replacement), subst(other, at, replacement))
    case .typeAbs(let bound, let body):
      let shifted = bug == "subst_tabs_no_shift" ? replacement : shiftTypes(replacement)
      return .typeAbs(bound, subst(body, at, shifted))
    case .typeApp(let function, let type):
      return .typeApp(subst(function, at, replacement), type)
    }
  }

  /// Whether replacing the term variable `at` lowers the variable `number`.
  private func isDropped(_ number: Int32, _ at: Int32) -> Bool {
    switch bug {
    case "subst_var_flip": number < at
    case "subst_var_no_decr": false
    default: number > at
    }
  }

  /// `term` with `replacement` in place of the type variable `at`, whose binder goes.
  private func substType(
    _ term: SystemFTerm, _ at: Int32, _ replacement: SystemFType
  ) -> SystemFTerm {
    switch term {
    case .variable: return term
    case .abs(let type, let body):
      return .abs(subst(type, at, replacement), substType(body, at, replacement))
    case .app(let one, let other):
      return .app(substType(one, at, replacement), substType(other, at, replacement))
    case .typeAbs(let bound, let body):
      let shifted = bug == "subst_typ_tabs_no_shift" ? replacement : shift(replacement)
      let within = bug == "subst_typ_tabs_no_incr" ? at : at + 1
      return .typeAbs(subst(bound, at, replacement), substType(body, within, shifted))
    case .typeApp(let function, let type):
      return .typeApp(substType(function, at, replacement), subst(type, at, replacement))
    }
  }

  /// One step: the leftmost, outermost application of an abstraction, under binders too, as the
  /// printed answers need; nil where there's none.
  func step(_ term: SystemFTerm) -> SystemFTerm? {
    switch term {
    case .variable: return nil
    case .abs(let type, let body): return step(body).map { next in .abs(type, next) }
    case .typeAbs(let bound, let body):
      return step(body).map { next in .typeAbs(bound, next) }
    case .app(.abs(_, let body), let argument): return subst(body, 0, argument)
    case .app(let function, let argument):
      if let next = step(function) { return .app(next, argument) }
      return step(argument).map { next in .app(function, next) }
    case .typeApp(.typeAbs(_, let body), let type): return substType(body, 0, type)
    case .typeApp(let function, let type):
      return step(function).map { next in .typeApp(next, type) }
    }
  }
}

/// The binders around a term, the nearest last, and the bug in moving their types.
struct SystemFScope: Sendable {
  private let reduction: SystemFReduction
  /// Each type variable's bound, as it was outside its binder.
  private(set) var bounds: [SystemFType] = []
  /// Each term variable's type, as it is here.
  private(set) var vars: [SystemFType] = []

  init(bug: String = "") {
    reduction = SystemFReduction(bug: bug)
  }

  func with(variable type: SystemFType) -> SystemFScope {
    var within = self
    within.vars.append(type)
    return within
  }

  func with(bound: SystemFType) -> SystemFScope {
    var within = self
    within.bounds.append(bound)
    within.vars = vars.map { type in reduction.shift(type) }
    return within
  }

  /// The type variable `number`'s bound, as it is here; nil where nothing binds it.
  private func bound(_ number: Int32) -> SystemFType? {
    guard (0..<bounds.count).contains(Int(number)) else { return nil }
    let bound = bounds[bounds.count - 1 - Int(number)]
    return (0...number).reduce(bound) { type, _ in reduction.shift(type) }
  }

  /// How many comparisons a subtyping takes before it's refused: a bug can make a variable its
  /// own bound, which never ends.
  private static let comparisons = 1_000

  /// Whether `one` is a subtype of `other`: the full rule, which lets the bounds of two `all`s
  /// differ. The printed answers are the smallest under the kernel rule too.
  func isBelow(_ one: SystemFType, _ other: SystemFType) -> Bool {
    var left = Self.comparisons
    return isBelow(one, other, &left)
  }

  private func isBelow(_ one: SystemFType, _ other: SystemFType, _ left: inout Int) -> Bool {
    if left == 0 { return false }
    left -= 1
    switch (one, other) {
    case (_, .top): return true
    case (.variable(let number), .variable(let same)) where number == same: return true
    case (.variable(let number), _):
      guard let bound = bound(number) else { return false }
      return isBelow(bound, other, &left)
    case (.arr(let from, let result), .arr(let otherFrom, let otherResult)):
      return isBelow(otherFrom, from, &left) && isBelow(result, otherResult, &left)
    case (.all(let bound, let body), .all(let otherBound, let otherBody)):
      return isBelow(otherBound, bound, &left)
        && with(bound: otherBound).isBelow(body, otherBody, &left)
    default: return false
    }
  }

  /// `type`, or the first of its bounds that isn't a variable; nil where there's none.
  func exposed(_ type: SystemFType) -> SystemFType? {
    var exposed = type
    for _ in bounds {
      guard case .variable(let number) = exposed else { break }
      guard let bound = bound(number) else { return nil }
      exposed = bound
    }
    return exposed.isVariable ? nil : exposed
  }

  /// The least type `term` has here; nil where it has none.
  func type(of term: SystemFTerm) -> SystemFType? {
    switch term {
    case .variable(let number):
      let at = vars.count - 1 - Int(number)
      return vars.indices.contains(at) ? vars[at] : nil
    case .abs(let type, let body):
      guard type.isClosed(bounds.count) else { return nil }
      return with(variable: type).type(of: body).map { result in .arr(type, result) }
    case .typeAbs(let bound, let body):
      guard bound.isClosed(bounds.count) else { return nil }
      return with(bound: bound).type(of: body).map { body in .all(bound, body) }
    case .app(let function, let argument):
      guard case .arr(let from, let result) = self.type(of: function).flatMap(exposed),
        let argument = self.type(of: argument), isBelow(argument, from)
      else { return nil }
      return result
    case .typeApp(let function, let type):
      guard type.isClosed(bounds.count),
        case .all(let bound, let body) = self.type(of: function).flatMap(exposed),
        isBelow(type, bound)
      else { return nil }
      return reduction.subst(body, 0, type)
    }
  }
}
