import Proptastic

/// Whose rules a path is drawn under: the separator it's joined with, and which hostile names it
/// draws. Provisional: which system's rules count is contested, so a minor release may change what's
/// drawn.
public enum PathProfile: Sendable, CaseIterable {
  /// POSIX's: joined with `/`, a backslash an ordinary character; `..`, `.git` in other cases and
  /// with code points macOS's HFS+ ignores, NFC and NFD, a backslash inside a name, and names past
  /// 255 characters.
  case posix
  /// Windows's: joined with `\`, a `/` a separator too; `..`, `.git` in other cases, its 8.3 short
  /// name `git~1`, device names such as `CON` and `COM1.txt`, trailing dots and spaces, NFC and
  /// NFD, a `/` inside a name, and names past 255 characters.
  case windows
  /// Every system's: joined with `/`, drawing each hostile name either of the others draws, for
  /// text that must be safe wherever it ends up. What `paths()` draws.
  case portable
}

/// Path text that must be safe on every system, `PathProfile.portable`'s: see `paths(_:)`. A
/// counterexample shrinks toward `a`. Provisional: a minor release may change what's drawn.
///
/// ```swift
/// // A path under a root, or nil for one that would leave it.
/// func joined(_ root: String, _ path: String) -> String? {
///   let names = path.split(separator: "/", omittingEmptySubsequences: false)
///   return names.contains { $0 == ".." || $0.isEmpty } ? nil : root + "/" + path
/// }
///
/// await forAll(paths()).check { path in
///   let names = joined("/srv", path)?.split(separator: "/") ?? []
///   #expect(!names.contains(".."))
/// }
/// ```
public func paths() -> Paths {
  paths(.portable)
}

/// Path text under `profile`'s rules, `paths(.windows)`: one to five names joined by its separator,
/// each an ordinary name or, one in four, a hostile one, such as `..`, `.Git`, `git~1`, `CON.txt`,
/// `a.` or a name past 255 characters; one try in 8, a path that broke a real tool, such as
/// `.Git/config`. CVE-2014-9390 let `.Git/config`, `git~1/config` or a `.git` with a code point
/// HFS+ ignores overwrite `.git/config`; Windows reads `CON.txt` as a device and `a.` as `a`. A
/// `String`, never a `URL` or `FilePath`: the bugs are in code that takes text, and some of these
/// names are no path on the system the test runs on. A counterexample shrinks toward `a`.
/// Provisional: which system's rules count is contested, so a minor release may change what it
/// draws.
public func paths(_ profile: PathProfile) -> Paths {
  Paths(rules: Rules.of(profile))
}

/// How often a path is one of its profile's edges: one try in 8, as every domain's edges.
let edgeChance = 1.0 / 8

/// How often a name is a hostile one.
let hostileChance = 0.25

/// How often a path goes on to another name.
let moreChance = 0.4

/// The most names a path has.
let mostNames = 5

/// Path text: made by `paths()` and `paths(_:)`.
public struct Paths: Domain {
  /// The rules of the profile it draws under.
  let rules: Rules

  /// Whether it's an edge, then each name, each past the first after a flag.
  public func draw(_ source: Source) -> String {
    let mark = source.mark
    if source.edge(edgeChance) {
      let edge = rules.edges[Int(source.even(UInt64(rules.edges.count - 1)))]
      let plain = source.checked(self, draws: edge, from: plainChoices(of: edge), same: sameText)
      source.plainly(from: mark, plain)
      return edge
    }
    let names = Names(rules: rules)
    let span = source.open(.list)
    var path = source.draw(names, in: .element)
    for _ in 1..<mostNames {
      let flag = source.mark
      guard source.flag(moreChance) else { break }
      path += String(rules.separator) + source.draw(names, in: .element, from: flag)
    }
    source.close(span)
    return path
  }

  /// No edge, then each name's choices, each past the first after a flag, then the end's flag.
  func plainChoices(of path: String) -> [UInt64]? {
    let parts = Array(path.unicodeScalars).split(
      separator: rules.separator, omittingEmptySubsequences: false)
    guard parts.count <= mostNames else { return nil }
    var choices: [UInt64] = [0]
    for (at, part) in parts.enumerated() {
      guard let name = rules.choices(ofName: Array(part)) else { return nil }
      choices += (at > 0 ? [1] : []) + name
    }
    return choices + (parts.count < mostNames ? [0] : [])
  }
}

/// Whether two texts are the same code points: Swift's `==` takes NFC and NFD as equal, and
/// they're two paths here.
func sameText(_ left: String, _ right: String) -> Bool {
  left.unicodeScalars.elementsEqual(right.unicodeScalars)
}

/// One name of a path under its rules: an ordinary one, or one of its hostile ones.
struct Names: Domain {
  /// The rules it draws under.
  let rules: Rules

  /// An ordinary name, then whether it's hostile: if not, whether it has an extension, and the
  /// extension; if so, which hazard, and the hazard's own choices.
  func draw(_ source: Source) -> String {
    let name = ordinaryName(source)
    guard source.flag(hostileChance) else {
      guard source.flag(extensionChance) else { return name }
      return name + "." + ordinaryExtension(source)
    }
    let hazard = rules.hazards[Int(source.even(UInt64(rules.hazards.count - 1)))]
    return hazard.draw(source, name: name, other: rules.other)
  }
}
