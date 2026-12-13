import Testing

@testable import Proptastic

/// 24 changes of `value` under `bound`, from the stream Java's test drew them from.
func changes(_ value: UInt64, bound: UInt64) -> [UInt64] {
  var random = Splittable(seed: targetingKey ^ value)
  return (0..<24).map { _ in changed(&random, value, bound: bound) }
}

// Each list is what the Java edition's `Mutations.changed` gave from the same stream.
@Suite struct ChangedTests {
  @Test func aSmallChoiceChangesAsJavasDoes() {
    #expect(
      changes(5, bound: 9) == [
        2, 9, 2, 9, 9, 9, 0, 2, 2, 9, 6, 0, 8, 4, 0, 5, 9, 9, 0, 9, 4, 7, 0, 2,
      ])
    #expect(
      changes(0, bound: 9) == [
        0, 1, 9, 9, 2, 9, 9, 0, 0, 0, 0, 0, 0, 0, 0, 9, 5, 1, 0, 4, 9, 1, 6, 0,
      ])
    #expect(
      changes(9, bound: 9) == [
        9, 9, 8, 9, 9, 4, 9, 3, 5, 9, 0, 0, 8, 9, 0, 9, 8, 9, 9, 8, 4, 9, 2, 9,
      ])
    #expect(
      changes(1_000, bound: 1_000) == [
        0x39f, 0x3e8, 0, 0, 0x1f4, 0x3e8, 0x3e8, 0, 0, 0x3e7, 0x3e8, 0x1f4, 0xfc, 0x3e8, 0x3e6,
        0x1f4, 0x71, 0, 0, 0x3e7, 0x3e8, 0x1a9, 0x3e8, 0x3e7,
      ])
  }

  @Test func aChoiceThatCanOnlyBe0Stays0AndDrawsWhatJavaDraws() {
    #expect(changes(0, bound: 0) == Array(repeating: 0, count: 24))
    var random = Splittable(seed: 0x5eed)
    let alternating = (0..<12).flatMap { _ in
      [changed(&random, 0, bound: 0), changed(&random, 5, bound: 9)]
    }
    #expect(
      alternating == [0, 3, 0, 0, 0, 9, 0, 8, 0, 2, 0, 0, 0, 2, 0, 6, 0, 9, 0, 9, 0, 4, 0, 2])
  }

  @Test func aLongsOverflowIsJavas() {
    #expect(
      changes(UInt64(Int64.max), bound: .max) == [
        0x3fff_ffff_ffff_ffff, 0x7fff_ffff_ffff_fffe, 0, 0x3fff_ffff_ffff_ffff, 0, 0, 0, 0,
        0x7fff_ffff_ffff_fff5, 0, 0x7fff_ffff_ffff_fffe, 0, 0x3fff_ffff_ffff_ffff, 0,
        0x7fff_ffff_ffff_fffe, 0, 0, 0x3fff_ffff_ffff_ffff, 0, 0, 0x7fff_ffff_ffff_fffe,
        0x7fff_ffff_ffff_fff3, 0x7fff_ffff_ffff_fffe, 0,
      ])
    #expect(
      changes(0x4000_0000_0000_0001, bound: .max) == [
        0, 0x4000_0000_0000_0002, 0, 0x2000_0000_0000_0000, 0, 0, 0x3fff_ffff_ffff_fffa, 0,
        0x4000_0000_0000_000c, 0x4000_0000_0000_0002, 0x4000_0000_0000_0002, 0x4000_0000_0000_0002,
        0, 0, 0x4000_0000_0000_0000, 0x3fff_ffff_ffff_fff6, 0, 0x4000_0000_0000_0002,
        0x3fff_ffff_ffff_fff7, 0x2000_0000_0000_0000, 0, 0, 0x2000_0000_0000_0000, 0,
      ])
  }

  @Test func aChoicePastALongsTopBitChangesAsJavasDoes() {
    #expect(
      changes(.max - 1, bound: .max) == [
        .max, .max, .max, 0xe9ca_1eb3_22c9_d8d9, 0xffff_ffff_ffff_fffd, 0xffff_ffff_ffff_fffc, 0,
        0xffff_ffff_ffff_fffc, 0xffff_ffff_ffff_fffc, 0xfe85_feb7_3614_e81e, .max,
        0x3072_f5dd_e96c_a12f, .max, 0x2dbc_3151_92e5_391b, 0xffff_ffff_ffff_fffc,
        0x1a14_d667_8985_bd78, 0xffff_ffff_ffff_fffc, 0xffff_ffff_ffff_fffd, 0xa204_67dc_2e10_f8b3,
        .max, 0xd, .max, .max, .max,
      ])
    #expect(
      changes(.max - 2, bound: .max) == [
        .max, 0xb289_55eb_1cbd_5404, 0xffff_ffff_ffff_fffa, 0x188c_f5f3_6893_51c9,
        0x2e8d_43e9_e317_f62a, 0xffff_ffff_ffff_fffc, .max, 6, 0xffff_ffff_ffff_ffef, .max, 7,
        0xffff_ffff_ffff_fffe, .max, 0xffff_ffff_ffff_fff1, 0xffff_ffff_ffff_fffe,
        0xffff_ffff_ffff_fffa, .max, 0x61fd_d9b5_5c9f_f9c0, 0xffff_ffff_ffff_fffe,
        0x1072_aed3_e07b_85f8, 0, .max, .max, 0xffff_ffff_ffff_fffa,
      ])
  }

  @Test func aFlagAndAStepAreJavas() {
    var flags = Splittable(seed: 0x5eed)
    #expect(
      (0..<12).map { _ in flags.nextBoolean() } == [
        false, true, false, false, false, true, false, false, true, false, true, true,
      ])
    var steps = Splittable(seed: 0x5eed)
    #expect(
      (0..<12).map { _ in steps.oneToSixteen() } == [8, 9, 12, 2, 14, 2, 2, 16, 5, 14, 13, 13])
  }
}
