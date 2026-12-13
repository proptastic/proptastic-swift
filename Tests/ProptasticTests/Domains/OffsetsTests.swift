import Foundation
import Testing

@testable import Proptastic

/// The offset `offsets()` draws from `choices`, as `java.time` writes it: `Z`, `+05:30`.
private func drawn(_ choices: String) throws -> String {
  let seconds = try replayed(offsets(), choices).value.secondsFromGMT()
  if seconds == 0 {
    return "Z"
  }
  let minutes = abs(seconds) / 60
  return "\(seconds < 0 ? "-" : "+")\(padded(minutes / 60, 2)):\(padded(minutes % 60, 2))"
}

@Suite struct OffsetsTests {
  /// What Java's `OffsetDomain` draws from each text's choices, printed by Java's edition.
  @Test func anOffsetDrawsFromItsChoicesAsJavasEditionDoes() throws {
    let goldens = [
      ("", "Z"), ("0 1", "+00:01"), ("0 2", "-00:01"), ("0 1080", "-09:00"), ("0 2160", "-18:00"),
      ("1 0", "Z"), ("1 1", "-03:30"), ("1 2", "+05:30"), ("1 9", "-18:00"),
      ("0 \(UInt64.max)", "-18:00"), ("0 2159", "+18:00"), ("1 8", "+18:00"),
    ]
    for (choices, wanted) in goldens {
      #expect(try drawn(choices) == wanted, "\(choices)")
    }
    #expect(try replayed(offsets(), "").choices == "0/0 0/2160")
  }

  /// Each offset is whole minutes within 18 hours, and an edge about one try in five.
  @Test func utcAndTheEdgesComeUpAboutOneTryInFive() {
    let drawn = sampled(offsets(), seed: 0x5eed, count: 40_000).map { zone in zone.secondsFromGMT()
    }
    #expect(drawn.allSatisfy { seconds in seconds % 60 == 0 && abs(seconds) <= 18 * 3_600 })
    let edges = Set(
      [0, -210, 330, 345, -570, -720, 765, 840, 1_080, -1_080].map { minutes in minutes * 60 })
    let share = 100 * Double(drawn.filter(edges.contains).count) / Double(drawn.count)
    #expect(abs(share - 20) < 1, "\(share)")
  }
}
