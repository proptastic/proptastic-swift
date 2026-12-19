/// What the pin of steps named by their names notes: typed pins come from the step builder (the
/// `stepBuilder` binding, E12).
let typedPins = "typed pins come from @StepBuilder"

/// One step as a failure shows it: for people, `withdraw("alice", 1)`, and as the source that pins
/// it, `step("withdraw", "alice", 1)`, nil when an argument has no source form.
struct Said: Equatable, Sendable {
  var shown: Spelled
  let source: Spelled?
  /// Whether its pin names the step by its name, `step("withdraw", …)`, so the pin line notes
  /// where typed pins come from; a step `@StepBuilder` made pins as its own call.
  var byName = true
  /// The step as an event lists it, its whole numbers in decimal, `withdraw("alice", 4294967295)`
  /// where it's shown `withdraw("alice", UInt32.max)` (decision 188).
  var raw: Spelled

  /// The step's text as a failure shows it, or, `raw`, as an event lists it.
  func text(raw wanted: Bool) -> String {
    (wanted ? raw : shown).flat
  }

  /// The step as one that kept `kept`, shown as making them: `let account1 = open()`, or `open()
  /// // keeps account1, account2` for several (decision 105).
  func keeping(_ kept: [KeptHandle]) -> Said {
    var said = self
    said.shown = making(shown, kept)
    said.raw = making(raw, kept)
    return said
  }

  /// `step` as making `kept`: `let account1 = open()`, or `open()  // keeps account1, account2`.
  private func making(_ step: Spelled, _ kept: [KeptHandle]) -> Spelled {
    switch kept.count {
    case 0: step
    case 1: .field(prefix: "let \(kept[0]) = ", value: step)
    default: .text(step.flat + "  // keeps " + kept.map(\.description).joined(separator: ", "))
    }
  }
}

/// How a stateful test's run ended (decision 32).
enum StepEnding: Equatable, Sendable {
  /// The invariant of this name didn't hold, at the start or after the last step.
  case broke(String)
  /// The last step recorded an issue, as a failed `#expect` does.
  case failed
  /// The last step threw (the `threw` binding, E11).
  case threw
  /// The run left the spec it follows (decision 34): keyed on `key`, the spec's name, so a new
  /// version of the spec is the same bug, and saying `more` once the failure is shown.
  case spec(key: String, more: Later)
}

/// What a failure says only once it's shown, as working it out may run TLC: shrinking makes many
/// failures, and only the last is shown. One is the same as another only when it's that one.
final class Later: Equatable, Sendable {
  let said: @Sendable () -> String

  init(_ said: @escaping @Sendable () -> String) {
    self.said = said
  }

  static func == (one: Later, other: Later) -> Bool { one === other }
}

/// What a stateful test's run did up to its failure: the steps it took, in order, the last of them
/// the one that failed or after which an invariant broke; the state's text after it, when the state
/// has one (the `stateText` binding, E9); and how it ended. A skipped step isn't here, so the steps
/// replay as listed. Steps on threads have their interleaving in place of the steps taken, which
/// shows, pins and keys the failure.
struct Trace: Equatable, Sendable {
  var taken: [Said]
  var state: String?
  var ending: StepEnding
  var threads: Interleaving?

  /// What keys the bug, so shrinking keeps it: the name of the invariant that broke, or the spec
  /// the run left; nil for a step's own failure, which is that failure's bug.
  var key: String? {
    if let threads { return threads.key }
    switch ending {
    case .broke(let name), .spec(let name, _): return name
    case .failed, .threw: return nil
    }
  }

  /// What the failure says once it's shown, beyond its message: a spec's, which may run TLC.
  var later: String {
    guard case .spec(_, let more) = ending else { return "" }
    return more.said()
  }

  /// The line under a step's own failure, `step 3 failed: withdraw("alice", 1)`, or `threw` for
  /// one that threw; nil when an invariant broke, whose message says it all.
  var line: String? {
    if let threads { return threads.line }
    let how: String
    switch ending {
    case .broke, .spec: return nil
    case .failed: how = "failed"
    case .threw: how = "threw"
    }
    return "step \(taken.count) \(how): \(taken[taken.count - 1].shown.flat)"
  }

  /// The steps numbered, a line each, and the state after the last where there's a text for it:
  /// what a failure shows under `shrunk steps:`.
  var text: String { text(raw: false) }

  /// ``text``, or, `raw`, as an event lists it, each step's whole numbers in decimal.
  func text(raw: Bool) -> String {
    if let threads { return threads.text(raw: raw) }
    guard !taken.isEmpty else { return "(none: it failed at the start)" }
    var lines = taken.enumerated().map { place, said in "\(place + 1). \(said.text(raw: raw))" }
    if let state { lines[lines.count - 1] += "    ← " + state }
    return lines.joined(separator: "\n")
  }

  /// The pin line, `.example(step("deposit", "alice", 1 as Int64), …)`; nil when an argument has
  /// no source form.
  var source: Spelled? {
    if let threads { return threads.source }
    let sources = taken.compactMap(\.source)
    guard sources.count == taken.count else { return nil }
    return .items(open: ".example(", items: sources, close: ")")
  }

  /// What the pin line notes: where typed pins come from, when it names a step by its name.
  var note: String { threads?.note ?? (taken.contains(where: \.byName) ? typedPins : "") }
}

/// The message of an invariant that broke after `taken`, or at the start when there are none:
/// `invariant "money is conserved" broke after step 3: withdraw("alice", 1)`.
func broke(_ invariant: String, after taken: [Said]) -> String {
  let name = Escaping.quoted(invariant)
  guard let last = taken.last else { return "invariant \(name) broke at the start" }
  return "invariant \(name) broke after step \(taken.count): \(last.shown.flat)"
}

/// `state`'s text, where its type says it, by `CustomStringConvertible` or
/// `CustomDebugStringConvertible`, with what can't be seen escaped; nil for any other state, as
/// `dump`'s text holds addresses that change from run to run (the `stateText` binding, E9).
func stateText(_ state: Any) -> String? {
  guard state is CustomStringConvertible || state is CustomDebugStringConvertible else {
    return nil
  }
  return Escaping.visible(String(describing: state))
}
