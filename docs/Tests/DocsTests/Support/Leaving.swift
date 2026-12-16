// A page that shows a file a failure left, its counterexample, its event, the manifest or a corpus
// entry: the property runs alone in a child process that keeps what it finds, in a folder of its
// own, and the file is held to `docs/output/<page>/<name>.txt`.
import Foundation
import Testing

/// The files a failing run leaves that a page shows.
enum Left {
  /// The counterexample saved under `counterexamples/`.
  case counterexample
  /// The entry recorded in the property's corpus folder.
  case corpusEntry
  /// `properties.json`, laid out over lines.
  case manifest
  /// The failure's event under `events/`, laid out over lines.
  case event
}

/// One property that fails on purpose, run so that it keeps what it finds, for a page that shows a
/// file it left.
struct Leaving {
  /// The capture's name: a page shows it as `<page>/<name>`.
  let name: String
  /// The property, by its test's id, as `Failing` names it.
  let test: String
  /// The seed it runs with.
  let seed: String
  /// Which file it shows.
  let file: Left
  /// The file's name, or its folder's for a corpus entry, as the page titles it.
  let named: String
}

/// What differs from run to run in an event, so is kept as the held file has it.
private let eachRun = ["run", "started", "durationMs"]

/// Runs each of `leaving` alone in a child process that keeps what it finds, the corpus recorded,
/// in a folder of its own, and holds the file it left to `docs/output/<page>/<name>.txt`.
func files(_ page: String, _ leaving: [Leaving]) throws {
  var kept: Set<String> = []
  for left in leaving {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("proptastic-docs-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let (build, corpus) = (folder.appending(path: "build"), folder.appending(path: "corpus"))
    try keeping(left, build: build, corpus: corpus)
    guard let (found, shown) = file(left.file, build: build, corpus: corpus) else {
      Issue.record("\(page)/\(left.name) left no file to show")
      continue
    }
    #expect(shown == left.named, "\(page)/\(left.name): the name its page titles it with")
    let held = Docs.output.appending(path: page).appending(path: "\(left.name).txt")
    var text = Docs.read(found)
    if left.file == .manifest || left.file == .event {
      text = laidOut(text.replacingOccurrences(of: build.path, with: ".build/proptastic"))
      text = keptEachRun(text, as: Docs.read(held))
    }
    try Docs.hold(held, to: text, named: "output/\(page)/\(left.name).txt")
    kept.insert("\(left.name).txt")
  }
  try Docs.stale(page, kept: kept)
}

/// Runs `left`'s property alone, keeping what it finds in `build`, its corpus recorded in `corpus`.
private func keeping(_ left: Leaving, build: URL, corpus: URL) throws {
  let under = [
    "PROPTASTIC_DIR": build.path, "PROPTASTIC_CORPUS": corpus.path,
    "PROPTASTIC_CORPUS_RECORD": "true", "PROPTASTIC_REPLAY": "true",
  ]
  let property = Failing(name: left.name, test: left.test, seed: left.seed, under: under)
  _ = try Child.run(property, under: under)
}

/// The file `left` names that a run left in `build` or `corpus`, and the name a page titles it
/// with: its own, or a corpus entry's folder's.
private func file(_ left: Left, build: URL, corpus: URL) -> (URL, String)? {
  let only = { (folder: URL) -> URL? in
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    let entries = names.filter { name in name != "property.txt" }
    return entries.count == 1 ? folder.appending(path: entries[0]) : nil
  }
  switch left {
  case .counterexample:
    return only(build.appending(path: "counterexamples")).map { ($0, $0.lastPathComponent) }
  case .event:
    return only(build.appending(path: "events")).map { ($0, $0.lastPathComponent) }
  case .manifest:
    return (build.appending(path: "properties.json"), "properties.json")
  case .corpusEntry:
    let folders = (try? FileManager.default.contentsOfDirectory(atPath: corpus.path)) ?? []
    guard folders.count == 1 else { return nil }
    return only(corpus.appending(path: folders[0])).map { ($0, folders[0]) }
  }
}

/// One JSON object, its fields in the order written, laid out a field a line, two spaces in for
/// each level, as a page shows it.
func laidOut(_ json: String) -> String {
  var layout = Layout()
  for character in json.trimmingCharacters(in: .whitespacesAndNewlines) {
    layout.take(character)
  }
  let empty = #"([\[{])\n *\n *([\]}])"#
  return layout.out.replacingOccurrences(of: empty, with: "$1$2", options: .regularExpression)
    + "\n"
}

/// JSON laid out as it's read, a character at a time.
private struct Layout {
  var out = ""
  var depth = 0
  var inString = false
  var escaped = false

  mutating func take(_ character: Character) {
    if inString {
      takeInString(character)
    } else {
      takeOutside(character)
    }
  }

  private mutating func takeInString(_ character: Character) {
    out.append(character)
    if escaped {
      escaped = false
    } else if character == "\\" {
      escaped = true
    } else if character == "\"" {
      inString = false
    }
  }

  private mutating func takeOutside(_ character: Character) {
    switch character {
    case "\"":
      inString = true
      out.append(character)
    case "{", "[":
      depth += 1
      out += String(character) + newline
    case "}", "]":
      depth -= 1
      out += newline + String(character)
    case ",": out += "," + newline
    case ":": out += ": "
    case "\n", " ", "\t", "\r": break
    default: out.append(character)
    }
  }

  private var newline: String { "\n" + String(repeating: "  ", count: depth) }
}

/// `text` with the fields that differ each run as `held` has them, so a run holds to it.
private func keptEachRun(_ text: String, as held: String) -> String {
  var text = text
  for field in eachRun {
    let key = "\"\(field)\": "
    guard let now = line(of: key, in: text), let shown = line(of: key, in: held) else { continue }
    text = text.replacingOccurrences(of: now, with: shown)
  }
  return text
}

/// The line of `text` that holds `key`, without its line break.
private func line(of key: String, in text: String) -> String? {
  text.split(separator: "\n").first { line in line.contains(key) }.map(String.init)
}
