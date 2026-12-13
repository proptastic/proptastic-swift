import ProptasticProbes
import Testing

@testable import Proptastic

/// A function of this module's, whose address a test's PC table names: Swift's own, so its
/// symbol's mangled name says it's in `ProptasticTests`.
private let swiftFunction: @convention(c) () -> Void = {}

/// A region of counters, and its PC table, the tests hand the process's probes as the compiler's
/// constructors would, once, for the process's life: a plain build has none of its own. Three
/// counters: one in this module's code, one the linker dropped, and one in the probes' C.
enum Registered {
  /// Where the counters are.
  static let counters: UInt = {
    let counters = UnsafeMutablePointer<UInt8>.allocate(capacity: 3)
    counters.initialize(repeating: 0, count: 3)
    let pcs = UnsafeMutablePointer<UInt>.allocate(capacity: 6)
    let function = UInt(bitPattern: unsafeBitCast(swiftFunction, to: Int.self))
    pcs.initialize(from: [function, 1, 8, 0, proptastic_probes_anchor(), 0], count: 6)
    __sanitizer_cov_8bit_counters_init(counters, counters + 3)
    __sanitizer_cov_pcs_init(pcs, pcs + 6)
    return UInt(bitPattern: counters)
  }()

  /// Sets the counters to `counts`.
  static func set(_ counts: [UInt8]) throws {
    let start = try #require(UnsafeMutablePointer<UInt8>(bitPattern: counters))
    start.update(from: counts, count: 3)
  }

  /// The counters as they are, every count.
  static func raw() -> [UInt8] {
    var counts = Array(repeating: UInt8(0), count: proptastic_probes_counters())
    #expect(proptastic_probes_snapshot(&counts, counts.count) == counts.count)
    return counts
  }
}

/// The probes' C, on regions and comparisons of each test's own.
@Suite struct ProbesTests {
  @Test func aRegionIsKeptOnceByWhereItStarts() {
    var regions = ProptasticRegions()
    #expect(proptastic_regions_keep(&regions, 0x1000, 3))
    #expect(!proptastic_regions_keep(&regions, 0x1000, 5))
    #expect(proptastic_regions_keep(&regions, 0x2000, 4))
    #expect(regions.kept == 2 && regions.calls == 3)
    #expect(proptastic_regions_total(&regions) == 7)
  }

  @Test func atMostSixtyFourRegionsAreKept() {
    var regions = ProptasticRegions()
    for index in 1...Int(PROPTASTIC_REGIONS) {
      #expect(proptastic_regions_keep(&regions, UInt(index), 1))
    }
    #expect(!proptastic_regions_keep(&regions, 0x1000, 1))
    #expect(regions.kept == Int(PROPTASTIC_REGIONS) && regions.calls == Int(PROPTASTIC_REGIONS) + 1)
    #expect(proptastic_regions_total(&regions) == Int(PROPTASTIC_REGIONS))
  }

  @Test func regionsAreCopiedOneAfterAnotherUpToTheRoom() {
    var bytes: [UInt8] = [1, 2, 3, 4, 5]
    bytes.withUnsafeMutableBufferPointer { buffer in
      var regions = ProptasticRegions()
      let start = UInt(bitPattern: buffer.baseAddress)
      proptastic_regions_keep(&regions, start + 3, 2)
      proptastic_regions_keep(&regions, start, 3)
      for room in [6, 5, 4, 1, 0] {
        var into = Array(repeating: UInt8(0), count: room)
        let copied = proptastic_regions_copy(&regions, &into, room)
        #expect(copied == min(room, 5))
        #expect(into.prefix(copied) == [4, 5, 1, 2, 3].prefix(copied))
      }
    }
  }

  /// A comparison of the constant `left` with 0, 8 bytes wide.
  func constant(_ left: UInt64) -> ProptasticCompare {
    ProptasticCompare(left: left, right: 0, caller: 0, width: 8, constant: true)
  }

  @Test func comparisonsAreKeptWhileArmedUpToTheirRoom() {
    var entries = Array(repeating: ProptasticCompare(), count: 2)
    entries.withUnsafeMutableBufferPointer { buffer in
      var compares = ProptasticCompares(
        entries: buffer.baseAddress, capacity: 2, next: 0, armed: false)
      proptastic_compares_keep(&compares, constant(1))
      #expect(compares.next == 0)
      proptastic_compares_arm(&compares, true)
      for left: UInt64 in [10, 11, 12] {
        proptastic_compares_keep(&compares, constant(left))
      }
      var taken = Array(repeating: ProptasticCompare(), count: 4)
      #expect(proptastic_compares_take(&compares, &taken, 4) == 2)
      #expect(taken.prefix(2).map(\.left) == [10, 11] && taken.allSatisfy { $0.left != 12 })
      #expect(compares.next == 0)
      proptastic_compares_keep(&compares, constant(13))
      proptastic_compares_keep(&compares, constant(14))
      #expect(proptastic_compares_take(&compares, &taken, 1) == 1 && taken[0].left == 13)
      proptastic_compares_keep(&compares, constant(15))
      proptastic_compares_arm(&compares, false)
      #expect(compares.next == 0 && !compares.armed)
    }
  }

  @Test func aSwitchsCasesAreEachAComparisonWithAConstant() {
    var entries = Array(repeating: ProptasticCompare(), count: 8)
    entries.withUnsafeMutableBufferPointer { buffer in
      var compares = ProptasticCompares(
        entries: buffer.baseAddress, capacity: 8, next: 0, armed: true)
      let cases: [UInt64] = [3, 16, 7, 42, 1_000]
      proptastic_compares_switch(&compares, 5, cases, 0xabc)
      var taken = Array(repeating: ProptasticCompare(), count: 8)
      #expect(proptastic_compares_take(&compares, &taken, 8) == 3)
      #expect(taken.prefix(3).map(\.left) == [7, 42, 1_000])
      #expect(
        taken.prefix(3).allSatisfy {
          $0.right == 5 && $0.width == 2 && $0.constant && $0.caller == 0xabc
        })
    }
  }
}
