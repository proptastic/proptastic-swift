import Testing

@testable import Proptastic

/// Each list is what Java 25's `SplittableRandom` gave from `new SplittableRandom(0x5eed)`, as
/// proptastic-rs's `splittable.rs` records them: a reference from outside this port.
@Suite struct SplittableTests {
  func drawn<T>(_ count: Int, _ draw: (inout Splittable) -> T) -> [T] {
    var random = Splittable(seed: 0x5eed)
    return (0..<count).map { _ in draw(&random) }
  }

  @Test func theLongsAreJavas() {
    #expect(
      drawn(3) { $0.nextLong() } == [
        0x09f1_fd9d_03f0_a9b4, 0x5532_7416_1bbf_8475, 0x5d5b_ca46_96b3_43b3,
      ])
  }

  @Test func aBoundedIntIsJavasWhetherTheBoundIsAPowerOfTwoOrNot() {
    #expect(drawn(12) { $0.below(3) } == [2, 1, 2, 2, 2, 1, 1, 2, 1, 2, 2, 1])
    #expect(drawn(12) { $0.below(8) } == [7, 0, 3, 1, 5, 1, 1, 7, 4, 5, 4, 4])
    // A bound past 2^30 redraws one value in four, so these went through the redraws.
    let big: [Int32] = [
      724_678_499, 691_113_701, 453_963_368, 651_923_390, 867_085_768, 187_934_663, 431_452_070,
      1_173_624_854, 1_422_897_982, 1_057_682_753, 1_492_555_315, 748_054_606,
    ]
    #expect(drawn(12) { $0.below(0x6000_0000) } == big)
  }

  @Test func aDoubleIsTheTop53BitsOfTheNextLongAsJavasIs() {
    #expect(
      drawn(3) { $0.nextDouble() } == [
        0.038_848_734_697_185_194, 0.332_801_108_739_429_8, 0.364_681_856_378_138_2,
      ])
  }

  @Test func aBoundedLongIsJavas() {
    #expect(drawn(8) { $0.longBelow(10) } == [6, 2, 5, 8, 6, 5, 4, 2])
    #expect(drawn(8) { $0.longBelow(16) } == [4, 5, 3, 13, 5, 10, 0, 1])
    let big: [Int64] = [
      0x04f8_fece_81f8_54da, 0x2a99_3a0b_0ddf_c23a, 0x2ead_e523_4b59_a1d9, 0x3869_4db6_3e91_2946,
      0x05f9_5b8b_7cc8_aa3a, 0x2f5b_fc95_ca9c_3e65, 0x14b6_6879_610e_bfc8, 0x0944_d34c_02e0_92d8,
      0x1f68_46ac_e59f_a393, 0x2c52_f8bd_b60a_e32c, 0x328d_6021_7d3d_a40d, 0x1157_b575_5447_46e6,
    ]
    #expect(drawn(12) { $0.longBelow(0x6000_0000_0000_0000) } == big)
  }

  /// The contract's fuzz workers: worker i's stream is `new SplittableRandom(mix64(seed +
  /// (i+1)·γ))`, and from 0x5eed its first two longs are the contract's.
  @Test(
    arguments: [
      (0, [0x1282_c5cd_2deb_cee8, 0xbed3_0645_e847_c38c]),
      (1, [0x59fe_8d43_528b_b8ad, 0x1f1a_2e9f_a1c3_22e8]),
    ] as [(UInt64, [UInt64])])
  func theWorkersStreamsAreTheContracts(worker: UInt64, longs: [UInt64]) {
    var random = Splittable(seed: mixed(0x5eed &+ (worker + 1) &* Splittable.gamma))
    #expect([random.nextLong(), random.nextLong()] == longs)
  }
}

@Suite struct StreamTests {
  /// FNV-1a's own test values.
  @Test(
    arguments: [
      ("", 0xcbf2_9ce4_8422_2325), ("a", 0xaf63_dc4c_8601_ec8c), ("foobar", 0x8594_4171_f739_67e8),
    ] as [(String, UInt64)])
  func fnv1aIsTheStandardOne(text: String, hash: UInt64) {
    #expect(fnv1a(text) == hash)
  }

  @Test func theStreamMixesTheSeedAndTheName() {
    #expect(streamSeed(Seed(0), name: "") == mixed(mixed(0x012E_7177) &+ fnv1a("")))
    #expect(
      streamSeed(Seed(0x5eed), name: "sorts()")
        == mixed(mixed(0x5eed ^ 0x012E_7177) &+ fnv1a("sorts()")))
  }

  @Test func seedsAFewApartDrawUnrelatedStreams() {
    let streams = (0..<4).map { streamSeed(Seed($0), name: "sorts()") }
    #expect(Set(streams).count == 4)
    for (first, second) in zip(streams, streams.dropFirst()) {
      #expect((first ^ second).nonzeroBitCount > 16)
    }
  }

  @Test func theNameDecidesTheStreamNotTheSuite() {
    #expect(streamSeed(Seed(1), name: "sorts()") != streamSeed(Seed(1), name: "sorts(xs:)"))
    #expect(streamSeed(Seed(1), name: "sorts()") == streamSeed(Seed(1), name: "sorts()"))
  }
}
