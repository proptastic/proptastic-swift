import Foundation
import Testing

@testable import Proptastic

/// The general categories escaped, as the contract's `escaping.categories` lists them.
let escapedCategories: Set = ["Cc", "Cf", "Cs", "Co", "Cn", "Zl", "Zp"]

/// Unicode's data the table is written from, kept beside the contract.
let unicodeData = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("unicode/DerivedGeneralCategory-\(escapingUnicode).txt")

/// Each code point's line of the data: its first and last point and whether its category is
/// escaped. A code point the data doesn't list is unassigned, Cn, as its `@missing` line says.
func escapedByTheData() throws -> [Bool] {
  let text = try String(contentsOf: unicodeData, encoding: .utf8)
  var escaped = [Bool](repeating: true, count: 0x11_0000)
  for line in text.split(separator: "\n") {
    let data = line.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
    guard !data.isEmpty else { continue }
    let parts = data.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
    let ends = parts[0].components(separatedBy: "..").compactMap { Int($0, radix: 16) }
    let first = try #require(ends.first)
    let last = try #require(ends.last)
    for point in first...last { escaped[point] = escapedCategories.contains(parts[1]) }
  }
  return escaped
}

/// `escaped`'s runs of `true`, each as its first and last point.
func ranges(_ escaped: [Bool]) -> [[UInt32]] {
  var ranges: [[UInt32]] = []
  for (point, isEscaped) in escaped.enumerated() where isEscaped {
    if let last = ranges.last?.last, Int(last) + 1 == point {
      ranges[ranges.count - 1][1] = UInt32(point)
    } else {
      ranges.append([UInt32(point), UInt32(point)])
    }
  }
  return ranges
}

@Suite struct EscapingTests {
  @Test func theTableIsUnicodesData() throws {
    let text = try String(contentsOf: unicodeData, encoding: .utf8)
    #expect(text.hasPrefix("# DerivedGeneralCategory-16.0.0.txt\n"))
    #expect(escapedRanges.map { [$0.first, $0.last] } == ranges(try escapedByTheData()))
  }

  @Test func eachRangesEndsAreEscapedAndThePointsBesideThemArent() {
    for range in escapedRanges {
      #expect(Escaping.held(range.first), "\(range.first)")
      #expect(Escaping.held(range.last), "\(range.last)")
      #expect(!Escaping.held(range.last + 1), "\(range.last + 1)")
      #expect(range.first == 0 || !Escaping.held(range.first - 1), "\(range.first)")
    }
    #expect(Escaping.escaped("\u{0}"))
    #expect(Escaping.escaped("\u{10ffff}"), "a noncharacter, unassigned")
  }

  @Test func aStringIsASwiftLiteralWithWhatCantBeSeenEscaped() {
    #expect(Escaping.quoted("right-to-left \u{202e} mark") == #""right-to-left \u{202e} mark""#)
    #expect(Escaping.quoted("a\"b\\c\nd\te\rf") == #""a\"b\\c\nd\te\rf""#)
    #expect(
      Escaping.quoted("\u{0}\u{7f}\u{85}\u{ad}\u{e0001}") == #""\u{0}\u{7f}\u{85}\u{ad}\u{e0001}""#)
    #expect(Escaping.quoted("é 😀 \u{a0}") == "\"é 😀 \u{a0}\"")
    #expect(Escaping.quoted("") == #""""#)
  }

  @Test func visibleTextEscapesOnlyWhatCantBeSeen() {
    #expect(Escaping.visible("Note(\"a\u{2066}b\")\n") == "Note(\"a\\u{2066}b\")\\u{a}")
    #expect(Escaping.visible("é \\ \"") == "é \\ \"")
  }
}
