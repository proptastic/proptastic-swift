// The probes in a build with sanitizer coverage, which `just probes` makes, and CI with it, on
// each toolchain: there the compiler calls the callbacks, which a plain build never does. These
// tests are compiled only into that build (`-DPROPTASTIC_INSTRUMENTED`), as in a plain one there's
// nothing for them to read; `just probes` fails when it runs none.
#if PROPTASTIC_INSTRUMENTED
  import Testing

  @testable import Proptastic

  /// Branches to reach, and a 32-bit magic number a search can't guess without its comparisons.
  func parse(_ bytes: [UInt8]) -> String {
    guard bytes.count >= 4 else { return "short" }
    let magic = bytes.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
    if magic == 0xCAFE_BABE {
      return bytes.count > 6 ? "class, long" : "class"
    }
    return bytes[0] > 200 ? "high" : "other"
  }

  /// A switch the compiler may keep as one, so its cases are comparisons too.
  func kind(_ value: UInt64) -> String {
    switch value {
    case 7: "seven"
    case 42: "answer"
    case 1_000: "thousand"
    case 65_537: "prime"
    default: "other"
    }
  }

  @Suite(.serialized) struct InstrumentedTests {
    let coverage = SanitizerCoverage(covering: ["InstrumentedTests"])

    /// The counters `run` reached, by index.
    func reached(by run: () -> Void) -> Set<Int> {
      coverage.reset()
      run()
      var counts: [UInt8] = []
      coverage.snapshot(into: &counts)
      return Set(counts.indices.filter { counts[$0] != 0 })
    }

    @Test func theTestBinaryHasCountersAndTellsThemApart() {
      #expect(coverage.counters > 0)
      #expect(coverage.attributed)
      #expect(coverage.loaded > 0)
      #expect(coverage.loaded < coverage.counters / 10)
    }

    @Test func pathsAreToldApartByTheirCounters() {
      let short = reached { _ = parse([1]) }
      let other = reached { _ = parse([1, 2, 3, 4]) }
      let magic = reached { _ = parse([0xCA, 0xFE, 0xBA, 0xBE]) }
      #expect(!short.isEmpty && !other.isEmpty && !magic.isEmpty)
      #expect(Set([short, other, magic]).count == 3)
      var features = Features()
      let inputs: [[UInt8]] = [[1], [1, 2, 3, 4], [1, 2, 3, 4], [0xCA, 0xFE, 0xBA, 0xBE]]
      let added = inputs.map { input in
        var counts: [UInt8] = []
        coverage.reset()
        _ = parse(input)
        coverage.snapshot(into: &counts)
        return features.add(counts)
      }
      #expect(added[0] > 0 && added[1] > 0 && added[2] == 0 && added[3] > 0)
      #expect(features.edges > 0 && features.count >= features.edges)
    }

    @Test func onlyTheCoveredModulesCount() {
      let none = SanitizerCoverage(covering: ["Elsewhere"])
      #expect(none.loaded == 0 && none.attributed)
      none.reset()
      _ = parse([0xCA, 0xFE, 0xBA, 0xBE])
      var counts: [UInt8] = []
      none.snapshot(into: &counts)
      #expect(counts.count == none.counters && counts.allSatisfy { $0 == 0 })
      #expect(SanitizerCoverage(covering: ["Proptastic"]).loaded == 0)
    }

    @Test func aComparisonWithAConstantIsKeptWhileArmed() {
      coverage.armCompares(true)
      defer { coverage.armCompares(false) }
      _ = parse([0xCA, 0xFE, 0xBA, 0xBE])
      let made = coverage.takeCompares()
      #expect(
        made.contains(Compare(width: 4, constant: true, left: 0xCAFE_BABE, right: 0xCAFE_BABE)))
      #expect(made.count <= SanitizerCoverage.mostCompares)
      _ = parse([1, 2, 3, 4])
      #expect(
        coverage.takeCompares().contains {
          $0.constant && $0.left == 0xCAFE_BABE && $0.right == 0x0102_0304
        })
      #expect(coverage.takeCompares().isEmpty)
    }

    @Test func aSwitchsCasesAreComparisons() {
      coverage.armCompares(true)
      defer { coverage.armCompares(false) }
      _ = kind(5)
      let constants = Set(coverage.takeCompares().filter(\.constant).map(\.left))
      #expect(constants.isSuperset(of: [7, 42, 1_000, 65_537]))
    }

    @Test func nothingIsKeptUnarmed() {
      coverage.armCompares(false)
      _ = parse([0xCA, 0xFE, 0xBA, 0xBE])
      #expect(coverage.takeCompares().isEmpty)
    }

    @Test func anotherModulesComparisonsAreLeftOut() {
      let none = SanitizerCoverage(covering: ["Elsewhere"])
      none.armCompares(true)
      defer { none.armCompares(false) }
      _ = parse([0xCA, 0xFE, 0xBA, 0xBE])
      #expect(none.takeCompares().isEmpty)
    }
  }
#endif
