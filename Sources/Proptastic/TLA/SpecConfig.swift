import Foundation
import ProptasticModels

/// What a spec's config and modules beside where its graph goes declare, as TLC would check it:
/// the config's constants as written, their values, the model values they name and its invariants,
/// and the modules' text without comments. Only what's declared is read, so it holds for any spec.
/// All empty when the config or the module isn't there.
struct SpecConfig: Sendable {
  let name: String
  let directory: URL
  /// The config, as written.
  var config = ""
  /// The modules' text, without comments.
  var sources = ""

  /// The config's keywords, each starting a section that runs to the next.
  static let keywords: Set = [
    "CONSTANTS", "CONSTANT", "INIT", "NEXT", "SPECIFICATION", "INVARIANTS", "INVARIANT", "PROPERTY",
    "PROPERTIES", "CONSTRAINTS", "CONSTRAINT", "ACTION_CONSTRAINTS", "ACTION_CONSTRAINT",
    "SYMMETRY", "VIEW", "ALIAS", "CHECK_DEADLOCK", "POSTCONDITION",
  ]

  /// Spec `files`' config and modules, whether or not its graph is there.
  init(_ files: SpecFiles) {
    name = files.name
    directory = files.directory
    let modules = files.modules
    guard let config = try? String(contentsOf: files.config, encoding: .utf8), !modules.isEmpty
    else { return }
    self.config = config
    let texts = modules.compactMap { module in try? String(contentsOf: module, encoding: .utf8) }
    sources = texts.map { text in Self.uncommented(text) + "\n" }.joined()
  }

  /// The config's constants as written, after `CONSTANTS`.
  var constants: String { section("CONSTANT") }

  /// The invariants the config names.
  var invariants: [String] { Words.words(Substring(section("INVARIANT"))) }

  /// Each constant the config sets, and its value as written, on one line: `Limit = 100`, `Orders
  /// = {A, B, C}`.
  var values: [Assigned] { Assigned.all(in: constants) }

  /// The model values the constants declare: names in their values that aren't constants.
  var modelValues: [String] {
    let assigned = values
    let constants = Set(assigned.map(\.name))
    var out: [String] = []
    for word in assigned.flatMap({ one in Words.words(Substring(one.value)) })
    where !constants.contains(word) && word != "TRUE" && word != "FALSE" && !out.contains(word) {
      out.append(word)
    }
    return out
  }

  /// The variables the modules declare, in the order they do: the names after each `VARIABLE` or
  /// `VARIABLES`, joined by commas.
  var variables: [String] {
    let text = Substring(sources)
    let spans = Words.spans(text)
    var out: [String] = []
    for (place, span) in spans.enumerated() where ["VARIABLE", "VARIABLES"].contains(text[span]) {
      for name in Self.listed(text, spans[place...]) where !out.contains(name) { out.append(name) }
    }
    return out
  }

  /// The config's lines that give its constants and model values to a module of proptastic's.
  var constantsConfig: String {
    var out = ""
    if !constants.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      out += "CONSTANTS\(constants)\n"
    }
    let models = modelValues
    if !models.isEmpty {
      out += "CONSTANTS\n" + models.map { model in "    \(model) = \(model)\n" }.joined()
    }
    return out
  }

  /// The text of every section `keyword`, or its plural, starts, joined.
  private func section(_ keyword: String) -> String {
    let text = Substring(Self.uncommented(config))
    let starts = Words.spans(text).filter { span in Self.keywords.contains(String(text[span])) }
    var out = ""
    for (place, start) in starts.enumerated() where Self.singular(text[start]) == keyword {
      let end = place + 1 < starts.count ? starts[place + 1].lowerBound : text.endIndex
      out += text[start.upperBound..<end]
    }
    return out
  }

  /// `CONSTANTS` as `CONSTANT` and `INVARIANTS` as `INVARIANT`: a config may say either.
  private static func singular(_ keyword: Substring) -> Substring {
    keyword == "CONSTANTS" || keyword == "INVARIANTS" ? keyword.dropLast() : keyword
  }

  /// The names a declaration lists, `a, b, c`, from the words `spans` of `text`, the first being
  /// the declaration's keyword.
  private static func listed(_ text: Substring, _ spans: ArraySlice<Range<Substring.Index>>)
    -> [String]
  {
    var out: [String] = []
    for (before, name) in zip(spans, spans.dropFirst()) {
      let between = text[before.upperBound..<name.lowerBound]
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard between == (out.isEmpty ? "" : ",") else { break }
      out.append(String(text[name]))
    }
    return out
  }

  /// `source` without its comments: each `(* … *)` a space, each `\* …` to the line's end nothing.
  static func uncommented(_ source: String) -> String {
    var out = ""
    var rest = Substring(source)
    while let comment = rest.firstRange(of: /\(\*|\\\*/) {
      out += rest[..<comment.lowerBound]
      let after = rest[comment.upperBound...]
      if rest[comment].hasPrefix("(") {
        out += " "
        rest = after.firstRange(of: "*)").map { close in after[close.upperBound...] } ?? ""
      } else {
        rest = after.firstIndex(of: "\n").map { end in after[end...] } ?? ""
      }
    }
    return out + rest
  }
}

/// A constant the config sets, and its value as written, on one line.
struct Assigned: Equatable, Sendable {
  let name: String
  let value: String

  /// `Limit = 100` or `Orders = {A, B, C}` in a config's `constants`: each name and its value, the
  /// last of a name given twice kept, where it was last given.
  static func all(in constants: String) -> [Assigned] {
    var out: [Assigned] = []
    var rest = Substring(constants)
    while let equals = rest.firstIndex(of: "=") {
      let before = rest[..<equals].trimmingSuffix(\.isWhitespace)
      let name = before.reversed().prefix(while: Words.inWord).reversed()
      let after = rest[rest.index(after: equals)...].drop(while: \.isWhitespace)
      let value = Self.value(after)
      if !name.isEmpty, !value.isEmpty {
        let one = Assigned(
          name: String(name),
          value: value.split(whereSeparator: \.isWhitespace).joined(separator: " "))
        out.removeAll { known in known.name == one.name }
        out.append(one)
      }
      rest = after[value.endIndex...]
    }
    return out
  }

  /// The value at the start of `after`: `{…}` to its closing brace, or up to a space or a brace.
  private static func value(_ after: Substring) -> Substring {
    guard after.first == "{" else {
      return after.prefix { character in
        !character.isWhitespace && character != "{" && character != "}"
      }
    }
    guard let close = after.firstIndex(of: "}") else { return after }
    return after[...close]
  }
}
