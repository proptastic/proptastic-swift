import Testing

@testable import Proptastic

/// Each list is what the Java edition's `Mutations.changed` gave from the same stream, as
/// proptastic-rs's `mutations.rs` records them: a reference from outside this port.
@Suite struct ChangedTests {
  /// 24 changes of `value` under `bound`, from the stream Java's test drew them from.
  func changes(_ value: UInt64, _ bound: UInt64) -> [UInt64] {
    var random = Splittable(seed: 0x7A26_E7ED_5EED ^ value)
    return (0..<24).map { _ in Changed.value(&random, value, bound: bound) }
  }

  @Test func aSmallChoiceChangesAsJavasDoes() {
    #expect(
      changes(5, 9) == [2, 9, 2, 9, 9, 9, 0, 2, 2, 9, 6, 0, 8, 4, 0, 5, 9, 9, 0, 9, 4, 7, 0, 2])
    #expect(
      changes(0, 9) == [0, 1, 9, 9, 2, 9, 9, 0, 0, 0, 0, 0, 0, 0, 0, 9, 5, 1, 0, 4, 9, 1, 6, 0])
    #expect(
      changes(9, 9) == [9, 9, 8, 9, 9, 4, 9, 3, 5, 9, 0, 0, 8, 9, 0, 9, 8, 9, 9, 8, 4, 9, 2, 9])
    #expect(
      changes(1_000, 1_000) == [
        0x39f, 0x3e8, 0, 0, 0x1f4, 0x3e8, 0x3e8, 0, 0, 0x3e7, 0x3e8, 0x1f4, 0xfc, 0x3e8, 0x3e6,
        0x1f4, 0x71, 0, 0, 0x3e7, 0x3e8, 0x1a9, 0x3e8, 0x3e7,
      ])
  }

  @Test func aLongsOverflowIsJavas() {
    #expect(
      changes(UInt64(Int64.max), UInt64.max) == [
        0x3fff_ffff_ffff_ffff, 0x7fff_ffff_ffff_fffe, 0, 0x3fff_ffff_ffff_ffff, 0, 0, 0, 0,
        0x7fff_ffff_ffff_fff5, 0, 0x7fff_ffff_ffff_fffe, 0, 0x3fff_ffff_ffff_ffff, 0,
        0x7fff_ffff_ffff_fffe, 0, 0, 0x3fff_ffff_ffff_ffff, 0, 0, 0x7fff_ffff_ffff_fffe,
        0x7fff_ffff_ffff_fff3, 0x7fff_ffff_ffff_fffe, 0,
      ])
    #expect(
      changes(0x4000_0000_0000_0001, UInt64.max) == [
        0, 0x4000_0000_0000_0002, 0, 0x2000_0000_0000_0000, 0, 0, 0x3fff_ffff_ffff_fffa, 0,
        0x4000_0000_0000_000c, 0x4000_0000_0000_0002, 0x4000_0000_0000_0002, 0x4000_0000_0000_0002,
        0, 0, 0x4000_0000_0000_0000, 0x3fff_ffff_ffff_fff6, 0, 0x4000_0000_0000_0002,
        0x3fff_ffff_ffff_fff7, 0x2000_0000_0000_0000, 0, 0, 0x2000_0000_0000_0000, 0,
      ])
  }

  @Test func aChoicePastALongsTopBitChangesAsJavasDoes() {
    #expect(
      changes(UInt64.max - 1, UInt64.max) == [
        UInt64.max, UInt64.max, UInt64.max, 0xe9ca_1eb3_22c9_d8d9, 0xffff_ffff_ffff_fffd,
        0xffff_ffff_ffff_fffc, 0, 0xffff_ffff_ffff_fffc, 0xffff_ffff_ffff_fffc,
        0xfe85_feb7_3614_e81e, UInt64.max, 0x3072_f5dd_e96c_a12f, UInt64.max, 0x2dbc_3151_92e5_391b,
        0xffff_ffff_ffff_fffc, 0x1a14_d667_8985_bd78, 0xffff_ffff_ffff_fffc, 0xffff_ffff_ffff_fffd,
        0xa204_67dc_2e10_f8b3, UInt64.max, 0xd, UInt64.max, UInt64.max, UInt64.max,
      ])
    #expect(
      changes(UInt64.max - 2, UInt64.max) == [
        UInt64.max, 0xb289_55eb_1cbd_5404, 0xffff_ffff_ffff_fffa, 0x188c_f5f3_6893_51c9,
        0x2e8d_43e9_e317_f62a, 0xffff_ffff_ffff_fffc, UInt64.max, 6, 0xffff_ffff_ffff_ffef,
        UInt64.max, 7, 0xffff_ffff_ffff_fffe, UInt64.max, 0xffff_ffff_ffff_fff1,
        0xffff_ffff_ffff_fffe, 0xffff_ffff_ffff_fffa, UInt64.max, 0x61fd_d9b5_5c9f_f9c0,
        0xffff_ffff_ffff_fffe, 0x1072_aed3_e07b_85f8, 0, UInt64.max, UInt64.max,
        0xffff_ffff_ffff_fffa,
      ])
  }

  @Test func anywhereDrawsUnderABoundNearALongsMostAsJavaDoes() {
    #expect(
      changes(100, 0x7fff_ffff_ffff_fffe) == [
        0x5c6d_590b_8b34_4674, 0, 0x63, 0x63, 0x5c, 0x7fff_ffff_ffff_fffe, 0x65,
        0x4a16_479a_2447_9f42, 0x63, 0x32, 0xc8, 0, 0x7fff_ffff_ffff_fffe, 0x61, 0x73,
        0x250c_7756_0b4d_6d01, 0xc8, 0x30ec_f7f4_0042_753e, 0, 0x54, 0x61, 0x67,
        0x16b2_b23a_0228_c58b, 0x32,
      ])
  }

  @Test func anywhereDrawsUnderALongsMostOrPastItAsJavaDoes() {
    #expect(
      changes(3, UInt64(Int64.max)) == [
        6, 2, 4, 0, 0x7fff_ffff_ffff_ffff, 0, 0, 6, 0, 1, 0, 0x7fff_ffff_ffff_ffff, 4,
        0x3e08_27e9_a509_fd30, 0x7fff_ffff_ffff_ffff, 6, 0x12f4_8b68_65d4_bdeb, 2, 0, 6, 2, 2, 0, 6,
      ])
    #expect(
      changes(3, UInt64.max - 4) == [
        6, 2, 4, 0, 0, 0, 0, 6, 0, 1, 0, 0, 4, 0x3e08_27e9_a509_fd30, 0, 6, 0x12f4_8b68_65d4_bdeb,
        2, 0, 6, 2, 2, 0, 6,
      ])
  }

  @Test func aChoiceThatCanOnlyBe0Stays0AndDrawsWhatJavaDraws() {
    #expect(changes(0, 0) == Array(repeating: 0, count: 24))
    // Each change of a choice under 0 draws from the stream as Java's does, so those after it are
    // Java's too.
    var random = Splittable(seed: 0x5eed)
    let alternating = (0..<12).flatMap { _ in
      [Changed.value(&random, 0, bound: 0), Changed.value(&random, 5, bound: 9)]
    }
    #expect(
      alternating == [0, 3, 0, 0, 0, 9, 0, 8, 0, 2, 0, 0, 0, 2, 0, 6, 0, 9, 0, 9, 0, 4, 0, 2])
  }

  @Test func anywhereUnderALongsMostDrawsAgainPastItAsJavaDoes() {
    var random = Splittable(seed: 0xA11)
    let drawn = (0..<16).map { _ in Changed.anywhere(upTo: UInt64(Int64.max), &random) }
    #expect(
      drawn == [
        0x7173_a4ee_6378_a370, 0x6a50_097e_ef03_084f, 0x7476_07d2_8a3b_d4b9, 0x702c_24a1_8685_c862,
        0x2f32_7166_8607_893c, 0x2475_2079_9379_0c04, 0x4c5e_409b_afa0_313d, 0x44d3_c2e5_0065_1a96,
        0x788a_efec_1c84_c8e8, 0x1266_18b8_a149_e8e2, 0x6fed_14c3_3287_f912, 0x5ad4_2219_e377_d8cf,
        0x2358_b73b_d88a_f155, 0x51a2_7a8d_d86d_587d, 0x410b_2dce_5bc5_5e8f, 0x0446_690c_784d_f725,
      ])
  }
}

/// Java 25's `SplittableRandom(0x5eed)`'s bounded ints from 1, as proptastic-rs's `splittable.rs`
/// records them.
@Suite struct SplittableSpansTests {
  func drawn<T>(_ draw: (inout Splittable) -> T) -> [T] {
    var random = Splittable(seed: 0x5eed)
    return (0..<12).map { _ in draw(&random) }
  }

  @Test func oneToSixteenIsJavasNextIntFrom1To17() {
    #expect(drawn { $0.oneToSixteen() } == [8, 9, 12, 2, 14, 2, 2, 16, 5, 14, 13, 13])
  }

  @Test func oneToEightIsJavasNextIntFrom1To9() {
    #expect(drawn { $0.oneToEight() } == [8, 1, 4, 2, 6, 2, 2, 8, 5, 6, 5, 5])
  }

  @Test func aPlaceIsJavasNextIntBelowTheCount() {
    #expect(drawn { $0.place(below: 3) } == [2, 1, 2, 2, 2, 1, 1, 2, 1, 2, 2, 1])
  }
}
