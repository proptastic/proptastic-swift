/// Between one column and the next.
private let gap = "   "

/// A detail, as where a thread paused, under its step's text.
private let detailed = "     "

/// How a step ended, under its step's text.
private let answered = "   "

/// One thing a thread did, as its column shows it.
enum Move: Equatable, Sendable {
  /// The thread started its `number`th step, from 1.
  case started(thread: Int, number: Int)
  /// A detail of the step the thread is in: `paused before it takes "London"`.
  case detail(thread: Int, text: String)
  /// How the thread's step ended: `skipped`, `threw TooMuch: 60 is too much`.
  case ended(thread: Int, text: String)
  /// The thread took a lock, `locks`, or let it go, `unlocks`, named as the schedule names it.
  case held(thread: Int, verb: String, lock: String)
}

/// What steps run on threads did, in the order they did it, as a failure shows it (decisions 39,
/// 109 and 111): the steps taken first, numbered, then a column for each thread, its steps
/// numbered, time going down, and under each step what it did and how it ended. The columns side
/// by side are the interleaving; read down one, they're that thread's steps. With it, what the
/// failure leads with under its message, and what keys it.
///
/// ```text
/// thread 1          thread 2
/// 1. approve(60)
///                   1. approve(60)
///                   2. take(60)
/// 2. take(60)
/// ```
struct Interleaving: Equatable, Sendable {
  var events: [Move]
  /// The steps taken first, in order, as each is shown and pinned.
  var first: [Said]
  /// Each thread's steps, as its pin replays them.
  var threads: [[Said]]
  /// The line naming the step whose own failure it was, under its message.
  var line: String?
  /// What keys the bug: `stuck`, `no order`, `invariant <name>`; none for a step's own failure.
  var key: String?

  /// `first` and the steps taken first, numbered, when there are any; then the threads' columns,
  /// unless no thread started a step.
  var text: String { text(raw: false) }

  /// ``text``, or, `raw`, as an event lists it, each step's whole numbers in decimal.
  func text(raw: Bool) -> String {
    var lines: [String] = []
    if !first.isEmpty {
      lines.append("first")
      lines += first.enumerated().map { place, said in "\(place + 1). \(said.text(raw: raw))" }
      if events.isEmpty { return lines.joined(separator: "\n") }
    }
    let cells = self.cells(raw: raw)
    var widths = threads.indices.map { thread in header(thread).count }
    for (thread, cell) in cells { widths[thread] = max(widths[thread], cell.unicodeScalars.count) }
    lines.append(headers(widths))
    for (thread, cell) in cells {
      let before = widths[..<thread].reduce(0) { sum, width in sum + width + gap.count }
      lines.append(String(repeating: " ", count: before) + cell)
    }
    return lines.joined(separator: "\n")
  }

  /// Each event as its column shows it, after its thread, the locks in as few lines as say them.
  private func cells(raw: Bool) -> [(Int, String)] {
    compacted(events).map { event in
      switch event {
      case .started(let thread, let number):
        (thread, "\(number). \(threads[thread][number - 1].text(raw: raw))")
      case .detail(let thread, let text): (thread, detailed + text)
      case .ended(let thread, let text): (thread, answered + "→ " + text)
      case .held(let thread, let verb, let lock): (thread, detailed + verb + " " + lock)
      }
    }
  }

  /// The pin, `.example(first([…]), thread([…]), thread([…]))`, the `first` only when steps went
  /// first; none when a step's arguments have no source form.
  var source: Spelled? {
    var parts: [Spelled] = []
    if !first.isEmpty {
      guard let part = part("first([", first) else { return nil }
      parts.append(part)
    }
    for steps in threads {
      guard let part = part("thread([", steps) else { return nil }
      parts.append(part)
    }
    return .items(open: ".example(", items: parts, close: ")")
  }

  /// What the pin line notes: where typed pins come from, when it names a step by its name.
  var note: String {
    (first + threads.joined()).contains(where: \.byName) ? typedPins : ""
  }
}

/// `thread([step(…), …])`, opened by `open`, or none when a step has no source form.
private func part(_ open: String, _ steps: [Said]) -> Spelled? {
  let sources = steps.compactMap(\.source)
  guard sources.count == steps.count else { return nil }
  return .items(open: open, items: sources, close: "])")
}

/// `thread 1`: the header over the column of the thread at `thread`, from 0.
private func header(_ thread: Int) -> String {
  "thread \(thread + 1)"
}

/// Each thread's header over its column, as wide as `widths` says.
private func headers(_ widths: [Int]) -> String {
  widths.indices.map { thread in
    let header = header(thread)
    guard thread + 1 < widths.count else { return header }
    return header + String(repeating: " ", count: widths[thread] - header.count) + gap
  }
  .joined()
}
