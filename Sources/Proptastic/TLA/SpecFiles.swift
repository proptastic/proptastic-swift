import Foundation

/// A spec's files beside where its graph goes, `directory`: its module and each it extends there,
/// and which version of the spec they are (decision 37).
struct SpecFiles {
  let name: String
  let directory: URL

  /// The module `<name>.tla`.
  var module: URL { directory.appendingPathComponent(name + ".tla") }

  /// The config `<name>.cfg`.
  var config: URL { directory.appendingPathComponent(name + ".cfg") }

  /// The spec's module and, depth first, each module it extends that's here.
  var modules: [URL] {
    var found: [URL] = []
    extended(name, into: &found)
    return found
  }

  /// Adds module `name` to `found`, if it's here and not found yet, then each it extends.
  private func extended(_ name: String, into found: inout [URL]) {
    let module = directory.appendingPathComponent(name + ".tla")
    guard !found.contains(module), let text = try? String(contentsOf: module, encoding: .utf8)
    else { return }
    found.append(module)
    let extends = text.split(separator: "\n").first { line in line.hasPrefix("EXTENDS") }
    guard let rest = extends?.dropFirst("EXTENDS".count), rest.first?.isWhitespace ?? false else {
      return
    }
    for other in Self.words(rest) { extended(other, into: &found) }
  }

  /// The spec's version (decision 37): a `\* version: X` comment line in its module, else `sha256:`
  /// over that module, the modules here it extends and its config; with no module here, `graph
  /// sha256:` over the graph `graph`.
  func version(graph: URL) -> String {
    guard let text = try? String(contentsOf: module, encoding: .utf8) else {
      return "graph " + LakeVersion.hash(directory, [graph])
    }
    for line in text.split(separator: "\n") where line.hasPrefix("\\* version: ") {
      let given = line.dropFirst("\\* version: ".count).trimmingSuffix(\.isWhitespace)
      if !given.isEmpty, !given.contains(where: \.isWhitespace) { return String(given) }
    }
    let config = FileManager.default.fileExists(atPath: self.config.path) ? [self.config] : []
    return LakeVersion.hash(directory, modules + config)
  }

  /// Each word of `text`, a letter or `_` then letters, digits and `_`.
  static func words(_ text: Substring) -> [String] {
    spans(text).map { span in String(text[span]) }
  }

  /// Where each word of `text` is.
  static func spans(_ text: Substring) -> [Range<Substring.Index>] {
    var out: [Range<Substring.Index>] = []
    var rest = text
    while let from = rest.firstIndex(where: inWord) {
      let end = rest[from...].firstIndex { character in !inWord(character) } ?? rest.endIndex
      if !rest[from].isNumber { out.append(from..<end) }
      rest = rest[end...]
    }
    return out
  }

  /// Whether `character` is a letter, a digit or `_`, as a TLA+ name's are.
  static func inWord(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || character == "_"
  }
}

extension Substring {
  /// The text without the characters at its end that `drop` says to drop.
  fileprivate func trimmingSuffix(_ drop: (Character) -> Bool) -> Substring {
    var end = endIndex
    while end > startIndex, drop(self[index(before: end)]) { end = index(before: end) }
    return self[startIndex..<end]
  }
}
