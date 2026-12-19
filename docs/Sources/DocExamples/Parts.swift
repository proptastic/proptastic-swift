/// One part of an example: a line at its left edge, the lines under it, and the comments and
/// attributes before it.
struct Part: Equatable {
  /// What a part is, which says where it goes in the test the example becomes.
  enum Kind: Equatable {
    /// An `import`, or an `#if` of imports: the file's, at its top.
    case imports
    /// A type, a function or anything with an attribute: the test's, or its suite's when it
    /// needs a type around it.
    case declaration
    /// Code that runs: the test's body.
    case statement
  }

  /// What it is.
  let kind: Kind
  /// Its first line's index in the listing.
  let first: Int
  /// Its lines.
  let lines: [String]

  /// The words that begin a declaration, after its modifiers.
  static let declarers: Set<Substring> = [
    "struct", "enum", "class", "actor", "protocol", "func", "typealias", "extension",
  ]
  /// The modifiers that may come before a declarer.
  static let modifiers: Set<Substring> = ["final", "private", "fileprivate", "static", "indirect"]

  /// The first line that isn't a comment or blank: what says the part's kind.
  var lead: Substring {
    let code = lines.first { line in !line.isEmpty && !line.hasPrefix("//") } ?? ""
    return Substring(code)
  }

  /// Its first word after its modifiers: `struct`, `func` or `protocol` for a declaration.
  var declarer: Substring {
    let words = lead.split(separator: " ")
    return words.first { !Part.modifiers.contains($0) } ?? ""
  }

  /// The kind of a part whose lines are `lines`.
  static func kind(of lines: [String]) -> Kind {
    let part = Part(kind: .statement, first: 0, lines: lines)
    let lead = part.lead
    if lead.hasPrefix("import ") || lead.hasPrefix("@testable import ") { return .imports }
    if lead.hasPrefix("#if") {
      let code = lines.filter { !$0.hasPrefix("#") && !$0.isEmpty }
      if code.allSatisfy({ $0.drop { $0 == " " }.hasPrefix("import ") }) { return .imports }
    }
    if lead.hasPrefix("@") || declarers.contains(part.declarer) { return .declaration }
    return .statement
  }

  /// `lines`, an example's, split into parts: one at each line at the left edge but a closing
  /// bracket, a leading dot or a directive's `#else` and `#endif`, with the comments and
  /// attributes before it.
  static func split(_ lines: [String]) -> [Part] {
    var starts: [Int] = []
    // Whether the part begun last holds only comments and attributes so far, which go with the
    // line after them.
    var leadingOnly = false
    for (index, line) in lines.enumerated() where !line.isEmpty {
      let opens = !line.hasPrefix(" ") && !continuations.contains { line.hasPrefix($0) }
      if starts.isEmpty || (opens && !leadingOnly) {
        starts.append(index)
        leadingOnly = leads(line)
      } else if !leads(line) {
        leadingOnly = false
      }
    }
    let ends = starts.dropFirst() + [lines.count]
    return zip(starts, ends).map { start, end in
      let part = Array(lines[start..<end])
      return Part(kind: kind(of: part), first: start, lines: part)
    }
  }

  /// Whether `line` goes with the line after it: a comment, or an attribute on a line of its own,
  /// `@Arbitrary`.
  static func leads(_ line: String) -> Bool {
    line.hasPrefix("//") || line.wholeMatch(of: #/@\w+(?<arguments>\(.*\))?/#) != nil
  }

  /// How a line at the left edge that goes on with the part before it begins.
  static let continuations = ["}", ")", "]", ".", "#else", "#elseif", "#endif"]
}
