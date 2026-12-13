import Testing

@testable import Proptastic

/// Decision 155: a cluster is written whole where the string has room for it, as the plain
/// choices of its characters with the length's flags between them, so its choices draw it again;
/// with no room, an edge character is drawn in its place.
@Suite struct ClustersTests {
  let family = "\u{1f468}\u{200d}\u{1f469}\u{200d}\u{1f467}"
  let keycap = "1\u{fe0f}\u{20e3}"

  /// `count` strings of `domain`, from `seed`, each as its scalars.
  func drawn(_ domain: Strings, seed: UInt64, count: Int) -> [[Unicode.Scalar]] {
    sampled(domain, seed: seed, count: count).map { text in Array(text.unicodeScalars) }
  }

  /// Whether `scalars` hold `part`'s scalars in a row.
  func holds(_ scalars: [Unicode.Scalar], _ part: String) -> Bool {
    let part = Array(part.unicodeScalars)
    return scalars.indices.contains { at in scalars[at...].starts(with: part) }
  }

  /// Whether `scalars` start with `part`'s scalars.
  func starts(_ scalars: [Unicode.Scalar], _ part: String) -> Bool {
    scalars.starts(with: part.unicodeScalars)
  }

  @Test func aClustersChoicesDrawItAgain() throws {
    let source = Source.random(0x5eed)
    var found: (text: String, choices: [Choice])?
    for _ in 0..<5000 where found == nil {
      let before = source.choices.choices.count
      let text = source.draw(strings())
      if holds(Array(text.unicodeScalars), family) {
        found = (text, Array(source.choices.choices[before...]))
      }
    }
    let (text, choices) = try #require(found)
    let unbounded = choices.map { choice in Choice(value: choice.value, bound: .max) }
    #expect(Source.replay(Choices(unbounded)).draw(strings()) == text)
  }

  @Test func aClusterIsWrittenWholeWhereTheresRoom() {
    let flagged = drawn(strings().ofLength(atLeast: 1), seed: 0x5eed, count: 20_000)
    // One in four is an edge, one in 99 of those a keycap: about 1 in 400 characters.
    let keycaps = flagged.filter { text in holds(text, keycap) }.count
    #expect(keycaps > 50, "\(keycaps)")
    let short = drawn(strings().ofLength(...2), seed: 0x5eed, count: 20_000)
    #expect(short.allSatisfy { text in !holds(text, family) })
    #expect(short.contains { text in holds(text, "\u{1f1fa}\u{1f1f8}") })
    let open = drawn(strings().ofLength(1...5), seed: 0x5eed, count: 20_000)
    #expect(open.contains { text in starts(text, keycap) })
    let exact = drawn(strings().ofLength(3), seed: 0x5eed, count: 20_000)
    #expect(exact.contains { text in holds(text, keycap) })
    #expect(exact.allSatisfy { text in text.count == 3 })
  }

  /// What a cluster writes ahead is all taken by the string it's in, its characters whole.
  @Test func whatAClusterWritesAheadIsAllTaken() {
    let source = Source.random(7)
    for length in [1, 2, 3, 5] {
      let domain = strings().ofLength(1...length)
      for _ in 0..<5000 {
        let text = Array(source.draw(domain).unicodeScalars)
        if let at = text.firstIndex(of: "\u{20e3}") {
          #expect(at >= 2 && text[at - 2] == "1" && text[at - 1] == "\u{fe0f}")
        }
        #expect(!source.flag(0))
      }
    }
  }
}
