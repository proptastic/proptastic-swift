/// One fact under a failure's header: its key, its value, and a note shown after it as a comment,
/// or empty. The note is for reading, not pasting, so only the value decides whether the block
/// stacks.
struct Fact: Equatable {
  var key: String
  var value: String
  var note = ""
}

/// The width a line may reach unless `COLUMNS` says otherwise.
let widthByDefault = 100

/// The narrowest width `COLUMNS` can set.
let narrowestWidth = 40

/// The facts that are for copying, whose length alone never stacks the block: of `replay`, `rerun`,
/// `failed at` and `saved`, Swift prints the first two, as the others are Rust's.
let copiedFacts: Set = ["replay", "rerun"]

/// The width a line may reach before the block stacks: `COLUMNS`, at least 40, else 100.
func lineWidth(columns: String?) -> Int {
  guard let columns, let said = Int(columns.trimmingWhitespace()) else { return widthByDefault }
  return max(said, narrowestWidth)
}

/// The draws one after another, `[0, 0], 7`, each broken to fit `width`, and each on a line of its
/// own when together they pass it or one spans lines.
func counterexampleText(_ draws: [Spelled], width: Int) -> String {
  let parts = draws.map { draw in draw.rendered(from: 0, indent: 0, width: width) }
  let flat = parts.joined(separator: ", ")
  let fits = flat.unicodeScalars.count <= width && !flat.contains("\n")
  return fits ? flat : parts.joined(separator: ",\n")
}

/// The header, the facts with their keys right-aligned on the colon, then any `!` warnings, which
/// take no part in the alignment (decision 13). The counterexample's key is the longest, so its line
/// keeps the two-space indent mutastic reads. When a value spans lines, or a line other than one
/// for copying passes `width`, every fact stacks: its key on a line, its value four spaces in below.
func block(_ header: String, facts: [Fact], warnings: [String], width: Int) -> String {
  let key = longestKey(facts)
  let stacked = stacks(facts, width: width)
  var out = header
  for fact in facts {
    out += "\n" + (stacked ? stackedLines(fact) : alignedLine(fact, key: key))
  }
  for warning in warnings {
    out += "\n  ! " + warning.replacingOccurrences(of: "\n", with: "\n    ")
  }
  return out
}

/// Whether every fact goes key on one line, value below: when a value spans lines, or a line
/// other than one for copying would pass `width`.
func stacks(_ facts: [Fact], width: Int) -> Bool {
  let key = longestKey(facts)
  return facts.contains { fact in
    let line = 2 + key + 2 + fact.value.unicodeScalars.count
    return fact.value.contains("\n") || (!copiedFacts.contains(fact.key) && line > width)
  }
}

/// The longest of the facts' keys.
private func longestKey(_ facts: [Fact]) -> Int {
  facts.map(\.key.count).max() ?? 0
}

/// `fact` on one line, its key padded to `key` wide: `  pin it: .example(1)  // a note`.
private func alignedLine(_ fact: Fact, key: Int) -> String {
  let pad = String(repeating: " ", count: key - fact.key.count)
  let note = fact.note.isEmpty ? "" : "  // " + fact.note
  return "  " + pad + fact.key + ": " + fact.value + note
}

/// `fact` stacked: its key on a line, then each line of its value and its note four spaces in.
private func stackedLines(_ fact: Fact) -> String {
  let lines = fact.value.split(separator: "\n", omittingEmptySubsequences: false)
  let note = fact.note.isEmpty ? [] : ["// " + fact.note]
  return (["  " + fact.key + ":"] + (lines.map(String.init) + note).map { "    " + $0 })
    .joined(separator: "\n")
}
