// The probes in a build with sanitizer coverage, which `just probes` makes, and CI with it, on
// each toolchain: there the compiler calls the callbacks, which a plain build never does. These
// tests are compiled only into that build (`-DPROPTASTIC_INSTRUMENTED`), as in a plain one there's
// nothing for them to read; `just probes` fails when it runs none.
#if PROPTASTIC_INSTRUMENTED
  import Foundation
  import Synchronization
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

  /// Whether `bytes` start with the magic bytes, each compared in turn, as a header reader does:
  /// a search climbs to them one byte at a time, which random tries never reach.
  func header(_ bytes: [UInt8]) -> Bool {
    bytes.count >= 4 && bytes[0] == 0xCA && bytes[1] == 0xFE && bytes[2] == 0xBA
      && bytes[3] == 0xBE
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
      #expect(counts.isEmpty)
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

    /// Where a `forAll(…)` is in a package of the test's own, which keeps its files.
    func origin() throws -> Origin {
      let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("proptastic-search-\(UUID().uuidString)")
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      try Data("// swift-tools-version: 6.2\n".utf8).write(
        to: root.appendingPathComponent("Package.swift"))
      return Origin(
        fileID: "InstrumentedTests/InstrumentedTests.swift",
        filePath: root.appendingPathComponent("Tests/T.swift").path, line: 1)
    }

    /// A coverage-guided search, armed as `fuzz` arms one, through the compiler's own counters
    /// and comparisons, finds the bug behind `header`'s magic bytes.
    @Test func anArmedSearchFindsWhatRandomTriesMiss() async throws {
      let origin = try origin()
      let answered = Answered()
      let wiring = Search.Wiring(
        probes: { modules in SanitizerCoverage(covering: modules) }, answers: { answered },
        first: { true })
      let id = Kept.identity(of: Tested.Identity(try #require(Test.current).id)).id
      let launch = Launch(environment: [
        "PROPTASTIC_FUZZ": id, "PROPTASTIC_FUZZ_SEED": "0x5eed", "PROPTASTIC_TRIES": "5000",
        "PROPTASTIC_FUZZ_COVER": "InstrumentedTests",
      ])
      let reports = Mutex<[String]>([])
      let reporting = Reporting { text in reports.withLock { $0.append(text) } }
      let property = forAll(lists(integers(UInt8.self)))
      await Search.Wiring.$current.withValue(wiring) {
        await property.check(reporting: reporting, keeping: origin, launch: launch) { bytes in
          if header(bytes) { throw CancellationError() }
        }
      }
      let said = answered.said.withLock { $0 }
      #expect(said.first?.hasPrefix("STARTED\t\(id)\t") == true)
      #expect(said.last?.hasPrefix("FOUND\tc") == true)
      let report = reports.withLock { $0.first } ?? ""
      #expect(report.contains("of a search"))
      #expect(report.contains("[0xCA, 0xFE, 0xBA, 0xBE]"))
    }
  }

  /// Answers kept for a test to read.
  final class Answered: Search.Answers {
    let said = Mutex<[String]>([])
    var stopping: Bool { false }

    func say(_ fields: [String]) {
      said.withLock { $0.append(fields.joined(separator: "\t")) }
    }
  }

#endif
