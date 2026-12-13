import ProptasticProbes
import Testing

@testable import Proptastic

/// The process's probes, with the region `Registered` hands them, as a search reads them. One at a
/// time, as they're the process's.
@Suite(.serialized) struct SanitizerCoverageTests {
  let coverage: SanitizerCoverage

  init() {
    _ = Registered.counters
    coverage = SanitizerCoverage(covering: ["ProptasticTests"])
  }

  @Test func onlyTheCoveredModulesCountersAreLoaded() {
    #expect(coverage.counters == 3)
    #expect(coverage.attributed)
    #expect(coverage.loaded == 1)
    #expect(SanitizerCoverage(covering: []).loaded == 0)
    #expect(
      SanitizerCoverage(covering: ["ProptasticTests"]).attribution.counted == [true, false, false])
  }

  @Test func withoutTheBinarysSymbolsEveryCounterButTheDroppedCounts() {
    for image in [nil, "/proptastic/none"] {
      let unread = SanitizerCoverage(covering: ["ProptasticTests"], image: image)
      #expect(!unread.attributed)
      #expect(unread.loaded == 2)
    }
  }

  @Test func aRegionHandedOverAgainIsntCountedTwice() throws {
    let calls = proptastic_probes_init_calls()
    let start = try #require(UnsafeMutablePointer<UInt8>(bitPattern: Registered.counters))
    __sanitizer_cov_8bit_counters_init(start, start + 3)
    #expect(proptastic_probes_init_calls() == calls + 1)
    #expect(proptastic_probes_counters() == 3)
    #expect(proptastic_probes_pc_entries() == 3)
  }

  @Test func aSnapshotHasTheCoveredCountsAndResetZeroesThem() throws {
    try Registered.set([5, 6, 7])
    var counts: [UInt8] = [9, 9, 9, 9, 9]
    coverage.snapshot(into: &counts)
    #expect(counts == [5, 0, 0])
    #expect(Registered.raw() == [5, 6, 7])
    coverage.reset()
    #expect(Registered.raw() == [0, 0, 0])
  }

  /// A comparison of each width and kind, and a switch, as the compiler's code calls them.
  func compareEachWay() {
    __sanitizer_cov_trace_cmp1(1, 2)
    __sanitizer_cov_trace_cmp2(3, 4)
    __sanitizer_cov_trace_cmp4(5, 6)
    __sanitizer_cov_trace_cmp8(7, 8)
    __sanitizer_cov_trace_const_cmp1(9, 10)
    __sanitizer_cov_trace_const_cmp2(11, 12)
    __sanitizer_cov_trace_const_cmp4(13, 14)
    __sanitizer_cov_trace_const_cmp8(15, 16)
    var cases: [UInt64] = [2, 64, 17, 18]
    __sanitizer_cov_trace_switch(19, &cases)
  }

  @Test func theCoveredCodesComparisonsAreKeptWhileArmed() {
    coverage.armCompares(true)
    defer { coverage.armCompares(false) }
    compareEachWay()
    #expect(
      coverage.takeCompares() == [
        Compare(width: 1, constant: false, left: 1, right: 2),
        Compare(width: 2, constant: false, left: 3, right: 4),
        Compare(width: 4, constant: false, left: 5, right: 6),
        Compare(width: 8, constant: false, left: 7, right: 8),
        Compare(width: 1, constant: true, left: 9, right: 10),
        Compare(width: 2, constant: true, left: 11, right: 12),
        Compare(width: 4, constant: true, left: 13, right: 14),
        Compare(width: 8, constant: true, left: 15, right: 16),
        Compare(width: 8, constant: true, left: 17, right: 19),
        Compare(width: 8, constant: true, left: 18, right: 19),
      ])
    #expect(coverage.takeCompares().isEmpty)
  }

  @Test func theFirstSixtyFourAreTaken() {
    coverage.armCompares(true)
    defer { coverage.armCompares(false) }
    for value: UInt64 in 0..<70 {
      __sanitizer_cov_trace_const_cmp8(value, 0)
    }
    #expect(coverage.takeCompares().map(\.left) == Array(0..<64))
  }

  @Test func nothingIsKeptUnarmedNorForCodeNotCovered() {
    coverage.armCompares(false)
    __sanitizer_cov_trace_cmp8(1, 2)
    var cases: [UInt64] = [1, 64, 3]
    __sanitizer_cov_trace_switch(4, &cases)
    #expect(coverage.takeCompares().isEmpty)
    let none = SanitizerCoverage(covering: [])
    none.armCompares(true)
    defer { none.armCompares(false) }
    __sanitizer_cov_trace_cmp8(1, 2)
    #expect(none.takeCompares().isEmpty)
  }

  @Test func theBinaryIsTheOneWithTheCallbacks() {
    let path = SanitizerCoverage.imagePath() ?? ""
    #expect(!path.isEmpty && !path.contains("\u{0}"))
    #expect(proptastic_probes_anchor() != 0)
    #expect(SanitizerCoverage.pcTable().count == 3)
  }
}
