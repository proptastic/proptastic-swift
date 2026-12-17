import Foundation

/// One input a property's corpus keeps: a file in its folder, `.proptastic/corpus/<name>/`, named
/// by its choices' hash (`Names.entry`), so the same input found twice is one entry:
///
///     proptastic.corpus/v1
///     choices=1/1 124/255 0/1
///     domain=3f1c0a9e2b7d4c65
///     input=xs = [124]
///
/// `domain` is the fingerprint of the property's domains when the entry was found: under another,
/// the entry is stale, as its choices may now draw another input.
struct Entry: Equatable {
  /// Its file's name.
  var name: String
  var choices: Choices
  /// The fingerprint of the domains it was found under; empty in an entry from before them.
  var domain: String
  /// The input as the failure showed it, for a person; empty when the file has none.
  var input: String

  /// An entry file's first line: the format and its major version.
  static let header = "proptastic.corpus/v1"

  /// The entry its file `name` holds in `text`; nil when it holds no choices it can read.
  init?(name: String, text: String) {
    let lines = text.lines
    func field(_ prefix: String) -> Substring? {
      lines.lazy.compactMap { $0.hasPrefix(prefix) ? $0.dropFirst(prefix.count) : nil }.first
    }
    guard let said = field("choices="), let choices = try? Choices(parsing: String(said)) else {
      return nil
    }
    let input = field("input=").map { String($0).trimmingWhitespace() } ?? ""
    self.init(
      name: name, choices: choices,
      domain: field("domain=").map { String($0).trimmingWhitespace() } ?? "",
      input: input.replacingOccurrences(of: "\\n", with: "\n"))
  }

  init(name: String, choices: Choices, domain: String, input: String) {
    self.name = name
    self.choices = choices
    self.domain = domain
    self.input = input
  }

  /// Its file's text: the header, its choices as a writer writes them, the fingerprint of the
  /// domains it was found under, and the input as the failure showed it, each line break `\n`.
  var text: String {
    let input = self.input.replacingOccurrences(of: "\n", with: "\\n")
    return "\(Self.header)\nchoices=\(choices)\ndomain=\(domain)\ninput=\(input)\n"
  }

  /// Its choices' hash, as a log line and mutastic's record name it: its file's name without
  /// `.txt`.
  var hash: String {
    name.hasSuffix(".txt") ? String(name.dropLast(".txt".count)) : name
  }

  /// Whether the domains, whose fingerprint is now `fingerprint`, have changed since this entry
  /// was found.
  func isStale(under fingerprint: String) -> Bool {
    domain != fingerprint
  }

  /// Fewer choices first, then the lower value at the first place they differ, then by name: the
  /// order a property replays its entries in.
  static func replayedBefore(_ one: Entry, _ other: Entry) -> Bool {
    let (values, others) = (one.choices.choices.map(\.value), other.choices.choices.map(\.value))
    if values.count < others.count { return true }
    if values.count > others.count { return false }
    if values.lexicographicallyPrecedes(others) { return true }
    if others.lexicographicallyPrecedes(values) { return false }
    return one.name < other.name
  }
}

/// A property's corpus: its folder, named by its key, and its domains' shape and fingerprint.
/// `property.txt` in the folder names the key and the shape, so a folder no property uses any more
/// can be found (decision 58).
struct Corpus {
  /// The property's folder.
  let folder: URL
  /// Its corpus key: its `.id`, or its test's id.
  let key: String
  /// Its domains' shape.
  let shape: String

  /// The folder's description of its property.
  static let description = "property.txt"

  /// The corpus of the property whose key is `key` and domains `shape`, under the corpus `root`.
  init(root: URL, key: String, shape: String) {
    folder = root.appendingPathComponent(Names.name(key))
    self.key = key
    self.shape = shape
  }

  /// The domains' fingerprint, which marks an entry found under other domains stale.
  var fingerprint: String { Names.fingerprint(shape) }

  /// Writes `property.txt`, unless it already says this: the key, the fingerprint and the shape.
  func describe() throws(FileError) {
    let file = folder.appendingPathComponent(Self.description)
    let said = "key=\(key)\ndomain=\(fingerprint)\nshape=\(shape)\n"
    if (try? Store.read(file)) == said { return }
    try Store.replace(file, with: said)
  }

  /// The entries, in the order they're replayed: a file that isn't one, half-written or foreign,
  /// is left out.
  func entries() -> [Entry] {
    // `property.txt` holds no `choices=` line, so it's no entry.
    let entries = Store.texts(in: folder).compactMap { file in
      (try? Store.read(file)).flatMap { $0 }.flatMap {
        Entry(name: file.lastPathComponent, text: $0)
      }
    }
    return entries.sorted(by: Entry.replayedBefore)
  }

  /// Adds the failing input `choices`, shown as `input`, unless it's there already under these
  /// domains. One there under others, stale, is written again under these: it has earned its place
  /// under the domains as they are. A file of its name that isn't an entry is left as it is.
  /// Whether it was new or written again.
  @discardableResult
  func add(_ choices: Choices, input: String) throws(FileError) -> Bool {
    let name = Names.entry(choices)
    let file = folder.appendingPathComponent(name)
    if let text = try Store.read(file),
      Entry(name: name, text: text).map({ !$0.isStale(under: fingerprint) }) ?? true
    {
      return false
    }
    let entry = Entry(name: name, choices: choices, domain: fingerprint, input: input)
    try Store.replace(file, with: entry.text)
    return true
  }

  /// Writes `entry` again under the domains' fingerprint now, the rest of its file as it was: its
  /// choices still decode the same under domains that changed in some other way, so it's still
  /// the input it was.
  func rekey(_ entry: Entry) throws(FileError) {
    let file = folder.appendingPathComponent(entry.name)
    guard let text = try Store.read(file) else { return }
    var lines = text.lines.filter { line in !line.hasPrefix("domain=") }
    if lines.last?.isEmpty == true { lines.removeLast() }
    let choices = lines.firstIndex { line in line.hasPrefix("choices=") }
    lines.insert(Substring("domain=\(fingerprint)"), at: choices.map { $0 + 1 } ?? lines.endIndex)
    try Store.replace(file, with: lines.joined(separator: "\n") + "\n")
  }
}
