/// What a span holds: one kind of draw, named as the contract's `counterexamples.spans` names it
/// (decision 108).
package enum Label: String, CaseIterable, Sendable {
  /// The property's draw: every value its check is handed.
  case draw
  /// A list, from its first choice to the flag that ends it.
  case list
  /// A set, as a list.
  case set
  /// A map, as a list of entries.
  case map
  /// A string, as a list of characters.
  case string
  /// A byte string, as a list of bytes, or one of its edges.
  case bytes
  /// One element of a list, a set, a string or a byte string: its flag, if any, and its value.
  case element
  /// One entry of a map: its flag, if any, its key and its value.
  case entry
  /// A value made from several draws: its fields.
  case record
  /// One field of a record.
  case field
  /// A pick of `oneOf` and its value.
  case variant
  /// An optional value: its flag and the value, if any.
  case optional
  /// A stateful test's steps, from the first flag to the one that ends them.
  case steps
  /// One step: its flag, its pick and its arguments.
  case step
  /// A step's arguments.
  case argument
  /// A filter: every value it drew.
  case filter
  /// One value a filter drew, kept or not.
  case attempt
  /// A recursive value, or a branch of one: all it draws, its own branches among it.
  case branch
}

/// Where each draw starts and ends in a try's choices, nested as the draws were: a list's span
/// holds its elements' spans, a record's its fields'. So the shrinker can work on a whole element
/// wherever its choices are, not only on runs of choices it guesses at. Only a replay the shrinker
/// asks for keeps them, and no file does: a replay works them out again from the draws.
struct Spans: Equatable, Sendable {
  /// One span: its label, its first choice, the place past its last (nil while it's open), and
  /// the span it's inside.
  struct Span: Equatable, Sendable {
    let label: Label
    let from: Int
    var to: Int?
    let parent: Int?
  }

  var spans: [Span] = []
  /// Where a span left open ends: past the last choice drawn.
  var end = 0

  var count: Int { spans.count }

  /// The place of the span's first choice.
  func from(_ span: Int) -> Int { spans[span].from }

  /// The place just past the span's last choice: `from` when it holds none.
  func to(_ span: Int) -> Int { spans[span].to ?? end }

  /// How many choices the span holds.
  func length(_ span: Int) -> Int { to(span) - from(span) }

  /// What kind of draw the span is.
  func label(_ span: Int) -> Label { spans[span].label }

  /// The span it's inside, nil for one outside any.
  func parent(_ span: Int) -> Int? { spans[span].parent }

  /// How many spans it's inside: 0 for one outside any.
  func depth(_ span: Int) -> Int {
    sequence(first: span) { inner in spans[inner].parent }.reduce(-1) { depth, _ in depth + 1 }
  }

  /// The spans labelled one of `kinds` drawn straight inside `parent`, one of these spans, or
  /// outside any span where it's nil, in the order drawn.
  func inside(_ parent: Int?, _ kinds: [Label]) -> [Int] {
    let first = parent.map { parent in parent + 1 } ?? 0
    return (first..<count).filter { span in
      spans[span].parent == parent && kinds.contains(label(span))
    }
  }

  /// The innermost span labelled one of `kinds` that holds the choice at `at`.
  func innermost(_ at: Int, _ kinds: [Label]) -> Int? {
    spans.indices.reversed().first { span in
      from(span) <= at && at < to(span) && kinds.contains(label(span))
    }
  }

  /// As the contract writes a span tree: each span its label and `[from,to)`, the spans inside it
  /// in braces, siblings apart by one space: `draw[0,5){list[0,5){element[0,2)}}`.
  var text: String {
    var out = ""
    var span = 0
    while span < count {
      if !out.isEmpty { out += " " }
      span = write(&out, span)
    }
    return out
  }

  /// Writes `span` and the spans inside it, which follow it: the place past them.
  private func write(_ out: inout String, _ span: Int) -> Int {
    out += "\(label(span).rawValue)[\(from(span)),\(to(span)))"
    var inner = span + 1
    while inner < count && spans[inner].parent == span {
      out += inner == span + 1 ? "{" : " "
      inner = write(&out, inner)
    }
    if inner > span + 1 { out += "}" }
    return inner
  }
}

/// The spans a replay records as its draws open and close them.
struct Recorder {
  private var spans: [Spans.Span] = []
  private var innermost: Int?

  /// Opens a span labelled `label` at the choice `from`, inside the span open now.
  mutating func open(_ label: Label, from: Int) -> Int {
    spans.append(Spans.Span(label: label, from: from, to: nil, parent: innermost))
    innermost = spans.count - 1
    return spans.count - 1
  }

  /// Ends `span` at `at`, the place past the last choice drawn, and any span inside it that a
  /// draw cut short left open.
  mutating func close(_ span: Int, at: Int) {
    while let open = innermost {
      spans[open].to = at
      innermost = spans[open].parent
      if open == span { break }
    }
  }

  /// How many spans `span` is inside.
  func depth(_ span: Int) -> Int { spans(end: 0).depth(span) }

  /// Whether `span` has ended.
  func isClosed(_ span: Int) -> Bool { spans[span].to != nil }

  /// The spans so far, each still open ending at `end`.
  func spans(end: Int) -> Spans {
    Spans(spans: spans, end: end)
  }
}
