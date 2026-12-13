import Testing

@testable import Proptastic

@Suite struct AttributionTests {
  /// A binary whose functions are where its symbols say, less 0x10000.
  let symbols = Symbols([
    Function(start: 0x1000, end: 0x1100, name: "__sanitizer_cov_pcs_init"),
    Function(start: 0x2000, end: 0x2100, name: "$s6Reader5parseyyF"),
    Function(start: 0x3000, end: 0x3100, name: "$s10Proptastic4SeedV5valueSivg"),
    Function(start: 0x4000, end: 0x4100, name: "$s5Other1fyyF"),
  ])

  /// A counter in each, one in none, and two the linker dropped, one past the first page.
  let pcs: [UInt64] = [0x12010, 0x13010, 0x14010, 0x15000, 8, 0x1000]

  @Test func onlyTheCoveredModulesFunctionsCount() {
    let attribution = Attribution(
      pcs: pcs, symbols: symbols, anchor: 0x11000, covering: ["Reader", "Proptastic"])
    #expect(attribution.attributed)
    #expect(attribution.counted == [true, false, false, false, false, false])
    #expect(attribution.loaded == 1)
    #expect(attribution.counts(caller: 0x12000) && attribution.counts(caller: 0x120ff))
    #expect(!attribution.counts(caller: 0x13010) && !attribution.counts(caller: 0x12100))
    #expect(!attribution.counts(caller: 0x2010))
  }

  @Test func whereTheSymbolsCantBeReadEveryCounterCountsButTheDropped() {
    for symbols in [nil, Symbols([Function(start: 0x2000, end: 0x2100, name: "$s6Reader1fyyF")])] {
      let attribution = Attribution(pcs: pcs, symbols: symbols, anchor: 0x11000, covering: [])
      #expect(!attribution.attributed)
      #expect(attribution.counted == [true, true, true, true, false, true])
      #expect(attribution.loaded == 5)
      #expect(attribution.counts(caller: 0x13010) && attribution.counts(caller: 0))
    }
    let paged = Attribution(pcs: [4095, 4096], symbols: nil, anchor: 0, covering: [])
    #expect(paged.counted == [false, true])
  }

  @Test func theCountsOfCountersThatDontCountAreLeftOut() {
    let attribution = Attribution(pcs: pcs, symbols: symbols, anchor: 0x11000, covering: ["Other"])
    var counts: [UInt8] = [1, 2, 3, 4, 5, 6, 7]
    attribution.leaveOut(&counts)
    #expect(counts == [0, 0, 3, 0, 0, 0, 7])
    var fewer: [UInt8] = [1, 2, 3]
    attribution.leaveOut(&fewer)
    #expect(fewer == [0, 0, 3])
  }
}
