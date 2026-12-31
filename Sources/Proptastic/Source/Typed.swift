/// The choices a try drew as the shrinker sees them: each with its bound, where each draw's span
/// starts and ends, and, where a draw found an edge, the other ways to draw the same values, so a
/// counterexample is ordered by its values, not by how they were found.
struct Typed: Equatable, Sendable {
  var choices: [Choice]
  var spans = Spans()
  /// The same values drawn with no edge, each by its domain's plain path; nil where none was.
  var plain: [Choice]?
  /// The same values, each a plain path drew that is an edge drawn as that edge; nil if none.
  var asEdges: [Choice]?
  /// Where each whole number that can trade an amount is, and with which others.
  var amounts: [Int: Amount] = [:]
  /// Where each day drawn from its place is, a time on it drawn next, in order.
  var days: [Int] = []

  /// Whether an amount can move from the choice at `first` to the one at `next`: they're drawn
  /// under one bound, so mean alike, or are whole numbers that trade.
  func shareAmounts(_ first: Int, _ next: Int) -> Bool {
    if choices[first].bound == choices[next].bound { return true }
    guard let amount = amounts[first] else { return false }
    return amount == amounts[next]
  }

  /// The choices that draw the same values with no edge: these, where no draw found one.
  var plainChoices: [Choice] { plain ?? choices }

  /// Whether a draw found an edge its domain's plain path also draws.
  var edged: Bool { plain != nil }
}

/// Which others a whole number drawn from 0 or more trades an amount with: those of its type whose
/// domain has the same most, though their bounds differ (decision 216).
struct Amount: Equatable, Sendable {
  let type: ObjectIdentifier
  /// The key of its domain's most.
  let most: UInt128
}

/// Whether `first` is simpler than `second`: ordered by their plain choices, so the smallest value
/// wins however it was found; between the same values drawn two ways, the one with no edge, then
/// by their own choices (decisions 43 and 80).
func simpler(_ first: Typed, _ second: Typed) -> Bool {
  switch order(first.plainChoices, second.plainChoices) {
  case .before: return true
  case .after: return false
  case .same where first.edged != second.edged: return second.edged
  case .same: return order(first.choices, second.choices) == .before
  }
}

/// Whether `first` comes before `second`: fewer characters past printable ASCII first, then
/// shortlex. So `"aaaaaa"` is simpler than `"aa😀"`, though it takes more choices (decision 43).
func order(_ first: [Choice], _ second: [Choice]) -> Order {
  let (unusualFirst, unusualSecond) = (unusual(first), unusual(second))
  if unusualFirst < unusualSecond { return .before }
  if unusualFirst > unusualSecond { return .after }
  return shortlex(first, second)
}

/// Whether `choice` is a character past printable ASCII, as strings draw them: a character's
/// choice is known by its bound, and its value is its place in strings' order.
func isUnusual(_ choice: Choice) -> Bool {
  choice.bound == StringOrder.bound && choice.value >= StringOrder.everyday
}

/// How many of `choices` are characters past printable ASCII.
func unusual(_ choices: [Choice]) -> Int {
  choices.lazy.filter(isUnusual).count
}

/// Which of two comes first.
enum Order {
  case before, same, after
}

/// Whether `first` comes before `second`: fewer choices first, then the lower value at the first
/// place they differ, bounds aside.
func shortlex(_ first: [Choice], _ second: [Choice]) -> Order {
  if first.count < second.count { return .before }
  if first.count > second.count { return .after }
  return inTurn(first.map(\.value), second.map(\.value))
}

/// Whether `first` comes before `second` by their values in turn, the lower first at the first
/// place they differ, then the shorter where one starts the other.
func inTurn(_ first: [UInt64], _ second: [UInt64]) -> Order {
  for (one, other) in zip(first, second) {
    if one < other { return .before }
    if one > other { return .after }
  }
  if first.count < second.count { return .before }
  if first.count > second.count { return .after }
  return .same
}

/// The choices from `from` up to `to` drew what `other` draws another way.
struct Form: Sendable {
  let from: Int
  let to: Int
  let other: [Choice]
}

/// The forms a try's draws said, in order and apart: each said replaces any inside it, as an edge
/// drawn inside another is the outer one's to say.
struct Forms: Sendable {
  private var forms: [Form] = []

  /// Says that the choices from `from` up to `to` drew what `other` draws another way.
  mutating func said(from: Int, to: Int, _ other: [Choice]) {
    forms.removeAll { inner in inner.from >= from }
    forms.append(Form(from: from, to: to, other: other))
  }

  /// `drawn`, each form's choices in place of the ones it replaces; nil if there are no forms.
  func replaced(_ drawn: [Choice]) -> [Choice]? {
    if forms.isEmpty { return nil }
    var out: [Choice] = []
    var at = 0
    for form in forms {
      out += drawn[at..<form.from]
      out += form.other
      at = form.to
    }
    return out + drawn[at...]
  }
}
