import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticPaths

/// What a name is to a file system, by rules of the test's own.
enum Kind: CaseIterable {
  case dotDot, gitCase, gitIgnorable, gitShort, device, trailing, normalization, separators, long
}

/// Whether `name`'s part before its first dot is a device name, in any case.
func isDevice(_ name: String) -> Bool {
  let base = name.split(separator: ".", omittingEmptySubsequences: false).first ?? ""
  return base.uppercased().wholeMatch(of: /(?<device>CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])/) != nil
}

/// `name` without its format characters: what HFS+ compares.
func visible(_ name: String) -> String {
  String(String.UnicodeScalarView(name.unicodeScalars.filter { each in !Escaping.escaped(each) }))
}

/// The kinds of hostile name `name` is, `other` being the separator its path isn't joined with.
func kinds(ofName name: String, other: Character) -> Set<Kind> {
  let scalars = Array(name.unicodeScalars)
  let shown = visible(name)
  let held: [Kind: Bool] = [
    .dotDot: sameText(name, ".."),
    .gitCase: sameText(name.lowercased(), ".git") && !sameText(name, ".git"),
    .gitIgnorable: !sameText(shown, name) && sameText(shown.lowercased(), ".git"),
    .gitShort: sameText(name.lowercased(), "git~1"),
    .device: isDevice(name),
    .trailing: !sameText(name, "..") && [".", " "].contains(scalars.last),
    .normalization: scalars.contains { each in
      (0x300...0x36F).contains(each.value) || (each.properties.isAlphabetic && !each.isASCII)
    },
    .separators: name.contains(other),
    .long: scalars.count > 255,
  ]
  return Set(held.filter { _, holds in holds }.keys)
}

/// The separator `profile` joins with, and the other.
func separators(_ profile: PathProfile) -> (joining: Character, other: Character) {
  profile == .windows ? ("\\", "/") : ("/", "\\")
}

/// `path`'s names under `profile`.
func names(_ path: String, _ profile: PathProfile) -> [String] {
  path.unicodeScalars.split(
    separator: separators(profile).joining.unicodeScalars.first ?? "/",
    omittingEmptySubsequences: false
  ).map { name in String(String.UnicodeScalarView(name)) }
}

/// The kinds of hostile name `path`'s names are, under `profile`.
func kinds(_ path: String, _ profile: PathProfile) -> Set<Kind> {
  Set(
    names(path, profile).flatMap { name in kinds(ofName: name, other: separators(profile).other) })
}

/// 1000 paths `profile` draws at random.
func drawnPaths(_ profile: PathProfile) -> [String] {
  sampled(paths(profile), seed: 0x5eed, count: 1_000)
}

/// Whether `profile`'s plain draw reaches `path`: its choices for it draw it again.
func reaches(_ profile: PathProfile, _ path: String) throws -> Bool {
  guard let plain = paths(profile).plainChoices(of: path) else { return false }
  return sameText(try replayed(paths(profile), textOf(plain)).value, path)
}

/// `choices` as choices' text, `0 3 1`.
func textOf(_ choices: [UInt64]) -> String {
  choices.map(String.init).joined(separator: " ")
}

/// The counterexample and pin lines of a property over `profile`'s paths that fails where `holds`
/// doesn't, each without its label.
func failure(_ profile: PathProfile, _ holds: @escaping (String) -> Bool) async -> [String] {
  let issues = await reported { reporting in
    await forAll(paths(profile)).seed(0x5eed).check(reporting: reporting) { path in
      #expect(holds(path))
    }
  }
  let lines = (issues.only ?? "").split(separator: "\n").map(String.init)
  return ["counterexample:", "pin it:"].map { label in
    let line = lines.first { line in line.contains(label) } ?? ""
    return String(line[(line.range(of: label)?.upperBound ?? line.endIndex)...])
      .trimmingCharacters(in: .whitespaces)
  }
}

@Suite struct PathsTests {
  @Test func eachProfileDrawsItsHostileNamesAndOnlyThose() {
    let wanted: [PathProfile: Set<Kind>] = [
      .posix: [.dotDot, .gitCase, .gitIgnorable, .normalization, .separators, .long],
      .windows: [
        .dotDot, .gitCase, .gitShort, .device, .trailing, .normalization, .separators, .long,
      ],
      .portable: Set(Kind.allCases),
    ]
    for profile in PathProfile.allCases {
      let found = Set(drawnPaths(profile).flatMap { path in kinds(path, profile) })
      #expect(found == wanted[profile], "\(profile)")
    }
    #expect(
      sampled(paths(), seed: 0x5eed, count: 200)
        == sampled(
          paths(.portable), seed: 0x5eed, count: 200))
  }

  @Test func ordinaryPathsStillComeUpWithUpToFiveNames() {
    for profile in PathProfile.allCases {
      let drawn = drawnPaths(profile)
      let ordinary = drawn.filter { path in kinds(path, profile).isEmpty }
      #expect(ordinary.count > drawn.count / 2, "\(profile)")
      #expect(drawn.allSatisfy { path in names(path, profile).count <= 5 }, "\(profile)")
      #expect(drawn.contains { path in names(path, profile).count == 5 }, "\(profile)")
    }
  }

  @Test func eachEdgeIsDrawnAndIsAPathThePlainDrawReaches() throws {
    for profile in PathProfile.allCases {
      let drawn = drawnPaths(profile)
      for edge in Rules.of(profile).edges {
        #expect(try reaches(profile, edge), "\(profile): \(edge)")
        #expect(drawn.contains { path in sameText(path, edge) }, "\(profile): \(edge)")
      }
    }
  }

  @Test func anEdgeSaysTheChoicesItsPlainDrawDrawsItFrom() throws {
    let source = Source.replay(try Choices(parsing: "1 7"))
    #expect(source.draw(paths()) == "aux.txt")
    let plain = try #require(source.typed.plain)
    #expect(textOf(plain.map(\.value)) == "0 0 0 1 4 2 1 1 19 1 23 1 19 0")
  }

  @Test func thePlainDrawReachesEachPathDrawn() throws {
    for profile in PathProfile.allCases {
      for path in drawnPaths(profile) {
        #expect(try reaches(profile, path), "\(profile): \(path)")
      }
    }
  }

  @Test func thePlainDrawSaysNothingOfAPathItCantDraw() throws {
    let unreachable = [
      "", "a/a/a/a/a/a", "A", ".git", "Con", "a.text", String(repeating: "a", count: 301),
      "a\\a\\a", ".g\u{200C}\u{200C}it", "gi~1", "a.  . ", "A\u{E9}", "abcdefghie\u{301}",
      String(repeating: "a", count: 255) + "A", String(repeating: "a", count: 255) + "\u{E9}",
      "a.b.c", "CON.", "con.abcd", "\u{E9}", "a\\", "\\a",
    ]
    for path in unreachable {
      #expect(paths().plainChoices(of: path) == nil, "\(path)")
    }
    for path in ["CON", "git~1", "a."] {
      #expect(try !reaches(.posix, path), "\(path)")
    }
    #expect(try reaches(.posix, String(repeating: "a", count: 256)))
    #expect(try reaches(.posix, String(repeating: "a", count: 300)))
  }

  @Test func aPathShrinksTowardA() async {
    for profile in PathProfile.allCases {
      #expect(await failure(profile) { _ in false } == ["\"a\"", ".example(\"a\")"], "\(profile)")
    }
  }

  @Test func aDeviceWithAnExtensionShrinksToTheFirstDeviceAndTheShortestExtension() async {
    // A guard that knows the device names but not that an extension leaves each a device.
    let refusesDevices = { (path: String) in
      path.split(separator: "/").contains { name in
        name.uppercased().wholeMatch(of: /(?<device>CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])/) != nil
      }
    }
    let found = await failure(.portable) { path in
      refusesDevices(path) || !kinds(path, .portable).contains(.device)
    }
    #expect(found.first == "\"CON.a\"")
  }

  @Test func dotGitInAnotherCaseShrinksToOneCapital() async {
    let found = await failure(.windows) { path in !kinds(path, .windows).contains(.gitCase) }
    #expect(found.first == "\".Git\"")
  }

  @Test func anIgnorableCodePointIsEscapedInThePinLine() async {
    let found = await failure(.posix) { path in !kinds(path, .posix).contains(.gitIgnorable) }
    #expect(found == ["\"\\u{200c}.git\"", ".example(\"\\u{200c}.git\")"])
  }

  @Test func aPathsNamesAreAListThatEndsWithItsLastName() throws {
    // `a/b`, then bytes: its list ends at the flag that ends it, beside the bytes', not around it.
    let source = Source.spanned(try Choices(parsing: "0 0 0 0 0 1 1 0 0 0 0 1 7 0").choices)
    let pathThenBytes = domain { source in
      (source.draw(paths()), source.draw(lists(integers(UInt8.self))))
    }
    _ = source.draw(pathThenBytes, in: .draw)
    #expect(
      source.typed.spans.text
        == "draw[0,14){list[1,11){element[1,5) element[5,10)} list[11,14){element[11,13)}}")
  }
}
