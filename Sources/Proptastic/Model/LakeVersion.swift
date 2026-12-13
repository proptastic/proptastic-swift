import Foundation

/// Which version of a Lean model a property followed, when its first line gives none (decision
/// 37): its Lake package's `version`, else `sha256:` and the first 8 hex digits of a SHA-256 over
/// its sources, which changes whenever they do. The sources are each `.lean` file outside `.lake`,
/// the lakefile, `lean-toolchain` and `lake-manifest.json`, each as its path from the project, with
/// `/`, then its bytes, in path order, as Java and Rust hash them.
enum LakeVersion {
  /// The files beside the `.lean` ones that make a Lake project's sources.
  static let named: Set = [
    "lakefile.toml", "lakefile.lean", "lean-toolchain", "lake-manifest.json",
  ]

  /// The Lake project at `project`'s version: its package's `version`, else a hash of its
  /// sources. None when there's no lakefile there to read.
  static func of(_ project: URL) -> String? {
    let read = { (name: String) in
      try? String(contentsOf: project.appendingPathComponent(name), encoding: .utf8)
    }
    if let toml = read("lakefile.toml") { return fromTOML(toml) ?? hash(project) }
    if let lean = read("lakefile.lean") { return fromLean(lean) ?? hash(project) }
    return nil
  }

  /// `version = "0.1.0"` at the start of a line of a lakefile.toml, before its first table, where
  /// the package's own settings are.
  static func fromTOML(_ text: String) -> String? {
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
      if line.hasPrefix("[") { return nil }
      guard line.hasPrefix("version") else { continue }
      let rest = line.dropFirst("version".count).drop(while: \.isWhitespace)
      guard rest.hasPrefix("=") else { continue }
      if let version = quoted(rest.dropFirst().drop(while: \.isWhitespace)) { return version }
    }
    return nil
  }

  /// `version := v!"0.1.0"` in a lakefile.lean, `version` a word of its own.
  static func fromLean(_ text: String) -> String? {
    var rest = Substring(text)
    while let found = rest.range(of: "version") {
      let before = text[..<found.lowerBound].last
      rest = text[found.upperBound...]
      guard
        !(before.map { character in character.isLetter || character.isNumber || character == "_" }
          ?? false)
      else { continue }
      let given = rest.drop(while: \.isWhitespace)
      guard given.hasPrefix(":=") else { continue }
      let literal = given.dropFirst(2).drop(while: \.isWhitespace)
      guard literal.hasPrefix("v!"), let version = quoted(literal.dropFirst(2)) else { continue }
      return version
    }
    return nil
  }

  /// The text between a leading `"` and the next, when there is some.
  private static func quoted(_ text: Substring) -> String? {
    guard text.hasPrefix("\"") else { return nil }
    let inside = text.dropFirst()
    guard let end = inside.firstIndex(of: "\""), end > inside.startIndex else { return nil }
    return String(inside[..<end])
  }

  /// `sha256:954f65bb`: each of the sources' path from `project` and its bytes, in path order.
  static func hash(_ project: URL) -> String {
    hash(project, sources(project))
  }

  /// `sha256:954f65bb`: each of `files`' path from `root` and its bytes, in path order.
  static func hash(_ root: URL, _ files: [URL]) -> String {
    let named = files.map { file in Source(path: relative(file, to: root), file: file) }
    var bytes: [UInt8] = []
    for source in named.sorted(using: KeyPathComparator(\.path)) {
      bytes += Array(source.path.utf8)
      if let data = try? Data(contentsOf: source.file) { bytes += data }
    }
    let digest = SHA256.digest(bytes).prefix(4)
    return "sha256:" + digest.map { byte in String(format: "%02x", byte) }.joined()
  }

  /// A source, by its path from the project.
  private struct Source {
    let path: String
    let file: URL
  }

  /// Each source of the Lake project at `project`, outside `.lake`, in no order.
  static func sources(_ project: URL) -> [URL] {
    let walked = FileManager.default.enumerator(
      at: project, includingPropertiesForKeys: [.isDirectoryKey])
    var found: [URL] = []
    while let file = walked?.nextObject() as? URL {
      if file.lastPathComponent == ".lake" {
        walked?.skipDescendants()
      } else if file.pathExtension == "lean" || named.contains(file.lastPathComponent) {
        found.append(file)
      }
    }
    return found
  }

  /// `file`'s path from `root`, its parts joined by `/`.
  private static func relative(_ file: URL, to root: URL) -> String {
    let parts = file.standardizedFileURL.pathComponents
    let base = root.standardizedFileURL.pathComponents
    return parts.dropFirst(base.count).joined(separator: "/")
  }
}
