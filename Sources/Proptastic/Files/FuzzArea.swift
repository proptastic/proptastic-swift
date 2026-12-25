import Foundation

/// The inputs a coverage-guided search kept for one property, in a fuzz-only area beside the
/// corpus, `.proptastic/fuzz/<name>/` in the package's root, `<name>` made from the property's id
/// (decision 90), so the next search of the property starts from them (decision 56). Each is a
/// file named by the first 16 hex digits of its choices' SHA-256, holding one line, `choices=` and
/// the choices' text, as the other editions write them. It isn't the corpus, which every run
/// replays: a search keeps far more than a run should.
///
/// A property keeps at most `PROPTASTIC_FUZZ_KEEP` inputs, and past that the least useful go first
/// (decision 99): the inputs already there that the search didn't keep, as they reached nothing
/// the rest didn't; then those it kept that were first to reach the fewest features, the longest
/// first, then the latest. A search that found a counterexample stopped before it ran every input
/// there, so those it didn't keep stay, and only its own past the cap go.
struct FuzzArea {
  /// The property's folder.
  let folder: URL

  /// The area's folder under the package's `.proptastic/`.
  static let path = ".proptastic/fuzz"

  /// The line an input's file holds, before its choices.
  static let prefix = "choices="

  /// What one search kept, in the order it kept them, with how many features each was the first
  /// to reach, and whether it found a counterexample.
  struct Searched {
    var kept: [Choices]
    var reached: [Int]
    var found: Bool
  }

  /// The area of the property whose id is `id`, under the area's `root`.
  init(root: URL, id: String) {
    folder = root.appendingPathComponent(Names.name(id))
  }

  /// The file's name an input is kept under: `<hash>.txt`.
  static func name(of choices: Choices) -> String {
    SHA256.hex(choices.text, digits: 16) + ".txt"
  }

  /// The inputs kept, in order of their files' names; none when there's no folder. A file that
  /// isn't an input is left out, as the corpus leaves one out.
  func inputs() -> [Choices] {
    Store.texts(in: folder).compactMap { file in
      let text = (try? Store.read(file)).flatMap { $0 }
      let line = text?.lines.first { $0.hasPrefix(Self.prefix) }
      return line.flatMap { try? Choices(parsing: String($0.dropFirst(Self.prefix.count))) }
    }
  }

  /// Writes what `search` kept, each input once, at most `cap` of them there after it, the folder
  /// made as the first is written; with a cap of 0, nothing, and what's there is left. A file
  /// that can't be removed is left past the cap: the next search starts from one more input.
  func write(_ search: Searched, cap: Int) throws(FileError) {
    guard cap > 0 else { return }
    let there = Store.texts(in: folder).map(\.lastPathComponent)
    let searched = Self.mostUsefulFirst(search)
    let keep = Self.kept(searched.map(\.name), there: there, found: search.found, cap: cap)
    for name in there where !keep.contains(name) {
      try? Store.delete(folder.appendingPathComponent(name))
    }
    for (name, choices) in searched where keep.contains(name) {
      try Store.replace(
        folder.appendingPathComponent(name), with: Self.prefix + choices.text + "\n")
    }
  }

  /// Writes `choices`, an input that ran past its limit, in `dir`, proptastic's directory, as
  /// `fuzz/hang-<hash>`, the first 8 hex digits of its SHA-256: the choices' text and a line's end,
  /// as the Java edition's worker writes it (decision 70).
  static func writeHang(_ choices: Choices, in dir: URL) throws(FileError) {
    let name = "hang-" + SHA256.hex(choices.text, digits: 8)
    try Store.replace(
      dir.appendingPathComponent("fuzz").appendingPathComponent(name), with: choices.text + "\n")
  }

  /// The search's inputs by their files' names, each once, the most useful first: the most
  /// features first reached, then the shortest choices' text, then the earliest kept.
  static func mostUsefulFirst(_ search: Searched) -> [(name: String, choices: Choices)] {
    let usefulness = search.kept.indices.map { index in
      let reached = index < search.reached.count ? search.reached[index] : 0
      return [-reached, search.kept[index].text.utf8.count, index]
    }
    let order = usefulness.sorted { $0.lexicographicallyPrecedes($1) }.map { $0[2] }
    var named: Set<String> = []
    return order.map { search.kept[$0] }.compactMap { choices in
      let name = Self.name(of: choices)
      return named.insert(name).inserted ? (name, choices) : nil
    }
  }

  /// The names to keep: after a search that ran to its end, its own first, then those there it
  /// didn't keep, in order of their names, at most `cap`; after one that found a counterexample,
  /// every one there, then its own while they fit.
  static func kept(_ searched: [String], there: [String], found: Bool, cap: Int) -> Set<String> {
    var keep = found ? Set(there) : Set(searched.prefix(cap))
    for name in found ? searched : there {
      guard keep.count < cap else { break }
      keep.insert(name)
    }
    return keep
  }
}
