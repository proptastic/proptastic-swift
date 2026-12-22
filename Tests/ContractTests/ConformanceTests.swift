import Foundation
import Testing

@testable import Proptastic

/// The Swift edition's side of the contract's conformance scenarios (decision 113): each scenario,
/// written in words in the contract, is a property here, and what its failure reports after the
/// check's own message, masked as the contract's masks say, is the scenario's report line for
/// line. Every edition runs the same scenarios against the same reports, so what's left after the
/// masks reads the same in all of them.
@Suite struct ConformanceTests {
  let conformance: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSON.read(Data(contentsOf: url))
    let contract = try #require(json as? [String: Any])
    conformance = try #require(contract["conformance"] as? [String: Any])
  }

  /// The masks this edition applies, in the contract's order: a new one fails until it's here.
  static let masks = ["test", "tries", "seed", "names", "pin", "facts"]

  /// Each scenario as a Swift property, by its id: what it reports, kept rather than recorded.
  static let scenarios: [String: @Sendable () async -> [String]] = [
    "C1": {
      await reported(forAll(lists(integers())).seed(1)) { xs in #expect(Set(xs).count == xs.count) }
    },
    "C2": { await reported(forAll(integers()).seed(1)) { number in #expect(number < 100) } },
    "C3": { await reported(forAll(strings()).seed(1)) { text in #expect(text.count < 3) } },
    "C4": { await reported(forAll(booleans()).seed(1)) { flag in #expect(!flag) } },
    "C5": {
      await reported(forAll(integers()).example(5).seed(1)) { number in #expect(number != 5) }
    },
    "C6": {
      await reported(forAll(lists(integers())).seed(1)) { xs in
        #expect(xs.reduce(0, &+) < 100)
      }
    },
    "C7": {
      await reported(forAll(doubles()).seed(1)) { number in #expect(!number.isInfinite) }
    },
    "C8": {
      let printed = [1.0e-5, 1.0e-4, 0.001, 9_999_999.0, 1.0e7, 0.300_000_000_000_000_04]
      return await reported(forAll(lists(doubles())).example(printed).seed(1)) { numbers in
        #expect(numbers.isEmpty)
      }
    },
    "C9": {
      let printed: [Float] = [2.441_406_2e-4, 1.0e-5, .leastNonzeroMagnitude, 1.677_721_6e7]
      return await reported(forAll(lists(floats())).example(printed).seed(1)) { numbers in
        #expect(numbers.isEmpty)
      }
    },
    "C10": {
      let waits = lists(integers(Int32.self).atLeast(0).atMost(100)).ofSize(5)
      return await reported(forAll(waits).seed(1)) { waits in #expect(waits.reduce(0, +) < 9) }
    },
  ]

  /// The entries of the contract's `conformance.<key>`.
  func entries(_ key: String) throws -> [[String: Any]] {
    let entries = try #require(conformance[key] as? [[String: Any]])
    #expect(!entries.isEmpty)
    return entries
  }

  @Test func theMasksAreTheContracts() throws {
    #expect(try entries("masks").map { mask in mask["mask"] as? String } == Self.masks)
  }

  @Test func eachScenarioIsASwiftProperty() throws {
    let ids = try entries("scenarios").compactMap { scenario in scenario["id"] as? String }
    #expect(Set(ids) == Set(Self.scenarios.keys))
  }

  @Test func eachScenarioReportsWhatTheContractSays() async throws {
    for scenario in try entries("scenarios") {
      let id = try #require(scenario["id"] as? String)
      let property = try #require(Self.scenarios[id])
      let issue = try #require(await property().only, "\(id)")
      #expect(masked(report(of: issue)) == scenario["report"] as? [String], "\(id)")
    }
  }

  @Test func theMasksLeaveWhatEveryEditionShares() {
    let report = """
      sortKeepsSize(limit:) failed after 1,024 tries (seed 0x5eed)
        shrunk counterexample: xs = [0, 0], limit = 3
                       pin it: .example([0, 0], 3)
                    failed at: Tests/SortTests.swift:4
                        rerun: PROPTASTIC_SEED=0x5eed swift test --filter 'Sort'
                        saved: .build/proptastic/counterexamples/c1.txt
      """
    #expect(
      masked(report) == [
        "<test> failed after <tries> (seed <seed>)",
        "  shrunk counterexample: [0, 0], 3",
        "                 pin it: <pin>",
      ])
  }

  @Test func aReportIsWhatFollowsTheChecksOwnMessage() {
    #expect(report(of: "Expectation failed\n\nit\n\nall") == "it\n\nall")
    #expect(report(of: "no message") == "no message")
  }
}

/// What `property` reports when it runs `body`, kept rather than recorded as issues, with no
/// setting from the environment and no files kept.
private func reported<Value>(
  _ property: Property<Value>, _ body: @escaping (Value) throws -> Void
) async -> [String] {
  let reports = Reports()
  await property.check(reporting: Reporting { text in reports.add(text) }, body)
  return reports.all
}

/// The reports a check made, kept across its tries.
private final class Reports: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []

  /// Keeps `report`.
  func add(_ report: String) { lock.withLock { kept.append(report) } }

  /// Every report kept, in order.
  var all: [String] { lock.withLock { kept } }
}

/// The report in `issue`: what follows the check's own message and the blank line after it.
private func report(of issue: String) -> String {
  guard let blank = issue.range(of: "\n\n") else { return issue }
  return String(issue[blank.upperBound...])
}

/// `report` with each of the contract's masks applied, in order, as lines: the facts' lines
/// left out, and the rest each masked.
private func masked(_ report: String) -> [String] {
  let facts = #/ *(?<key>rerun|failed at|saved): .*/#
  let lines = report.split(separator: "\n", omittingEmptySubsequences: false)
  return lines.filter { line in line.wholeMatch(of: facts) == nil }.map(masked(line:))
}

/// `line` with the masks that rewrite a line applied, in the contract's order.
private func masked(line: Substring) -> String {
  let test = #/^(?<test>\S+) failed /#
  let tries = #/ failed after (?<tries>1 try|[\d,]+ tries) /#
  let seed = #/\(seed (?<seed>0x[0-9a-f]+)\)/#
  let names = #/(?<before>counterexample: |, )(?<name>[a-z][A-Za-z0-9_]*) = /#
  let pin = #/^(?<key> *pin it: ).*$/#
  let header = String(line)
    .replacing(test, with: "<test> failed ", maxReplacements: 1)
    .replacing(tries, with: " failed after <tries> ", maxReplacements: 1)
    .replacing(seed, with: "(seed <seed>)", maxReplacements: 1)
  let unnamed = header.replacing(names) { match in match.output.before }
  return unnamed.replacing(pin, maxReplacements: 1) { match in match.output.key + "<pin>" }
}

extension Array {
  /// Its one element, or nil when it has none or more.
  var only: Element? { count == 1 ? first : nil }
}
