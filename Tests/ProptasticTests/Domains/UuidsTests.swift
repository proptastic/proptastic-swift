import Foundation
import Testing

@testable import Proptastic

/// The UUID `uuids()` draws from `choices`, as text.
private func drawn(_ choices: String) throws -> String {
  try replayed(uuids(), choices).value.uuidString.lowercased()
}

@Suite struct UuidsTests {
  /// The version, the high bits and the low bits, then the edge flag and which edge.
  @Test func aUUIDDrawsItsVersionThenItsBitsThenWhetherItsAnEdge() throws {
    #expect(try drawn("") == "00000000-0000-4000-8000-000000000000")
    #expect(
      try replayed(uuids(), "").choices == "0/1 0/1152921504606846975 0/4611686018427387903 0/0")
    #expect(try drawn("1") == "00000000-0000-7000-8000-000000000000")
    #expect(
      try drawn("0 1152921504606846975 4611686018427387903")
        == "ffffffff-ffff-4fff-bfff-ffffffffffff")
    #expect(try drawn("0 4096 1") == "00000000-0001-4000-8000-000000000001")
    #expect(try drawn("0 1 0") == "00000000-0000-4001-8000-000000000000")
    #expect(try drawn("0 5 5 1 0") == "00000000-0000-0000-0000-000000000000")
    #expect(try drawn("0 5 5 1 1") == "ffffffff-ffff-ffff-ffff-ffffffffffff")
  }

  @Test func everyDrawIsVersion4Or7WithRFC9562sVariant() {
    let drawn = sampled(uuids(), seed: 0x5eed, count: 2_000).map(\.uuid)
    let plain = drawn.filter { uuid in uuid.6 != 0 && uuid.6 != 0xFF }
    #expect(plain.allSatisfy { uuid in [4, 7].contains(uuid.6 >> 4) && uuid.8 >> 6 == 2 })
    #expect(Set(plain.map { uuid in uuid.6 >> 4 }) == [4, 7])
    let edges = drawn.count - plain.count
    #expect(abs(Double(edges) / Double(drawn.count) - 0.2) < 0.03, "\(edges)")
  }
}
