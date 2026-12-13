import Foundation
import Testing

@testable import Proptastic

/// Shrinks held to the contract's `shrinks.traces` (decision 176): each from the same start as the
/// Java and Rust editions', through the same candidates in the same order, to the same choices.
@Suite struct SharedShrinkTests {
  /// The traces that draw strings, which come with the strings themselves (SL3).
  static let awaitingStrings: Set<String> = [
    "four characters", "words that differ", "draws that differ",
  ]

  @Test func eachShrinkFollowsTheContractsTrace() async throws {
    let traces = try contractTraces()
    let shrinks = sharedShrinks()
    for name in shrinks.keys {
      #expect(traces.contains { trace in trace.scenario == name }, "\(name)")
    }
    var ran: [String] = []
    var expected: [String] = []
    for trace in traces where !Self.awaitingStrings.contains(trace.scenario) {
      let shrink = try #require(shrinks[trace.scenario], "\(trace.scenario)")
      ran.append("\(trace.scenario): \(try await shrink(trace.start).summary)")
      expected.append("\(trace.scenario): \(trace.summary)")
    }
    #expect(ran.count == 73)
    #expect(ran == expected)
  }

  @Test func everyTraceButTheStringsHasAShrink() throws {
    let names = Set(try contractTraces().map(\.scenario))
    #expect(names.subtracting(sharedShrinks().keys) == Self.awaitingStrings)
  }
}

/// One of the contract's traces: the scenario, where it starts, and what it comes to.
struct ContractTrace {
  let scenario: String
  let start: String
  let runs: Int
  let steps: Int
  let found: String
  let candidates: String

  var summary: String { "\(runs) \(steps) \"\(found)\" \"\(candidates)\"" }
}

/// The list at `path` in the pinned copy of the contract: `contractSection("shrinks", "traces")`.
func contractSection(_ path: String...) throws -> [[String: Any]] {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  let data = try Data(contentsOf: root.appendingPathComponent("contract/v1.json"))
  var section: Any = try JSONSerialization.jsonObject(with: data)
  for key in path {
    section = try #require((section as? [String: Any])?[key], "\(key)")
  }
  return try #require(section as? [[String: Any]])
}

/// The contract's `shrinks.traces`, from the pinned copy.
func contractTraces() throws -> [ContractTrace] {
  try contractSection("shrinks", "traces").map { trace in
    ContractTrace(
      scenario: try #require(trace["scenario"] as? String),
      start: try #require(trace["start"] as? String),
      runs: try #require(trace["runs"] as? Int), steps: try #require(trace["steps"] as? Int),
      found: try #require(trace["found"] as? String),
      candidates: try #require(trace["candidates"] as? String))
  }
}

/// What a shrink came to: how many candidates it ran, the steps, the choices found, and a hash of
/// every candidate, with its bounds, in the order run.
struct TraceSummary {
  let runs: Int
  let steps: Int
  let found: String
  let hash: UInt64

  var summary: String {
    let hex = String(hash, radix: 16)
    return
      "\(runs) \(steps) \"\(found)\" \"\(String(repeating: "0", count: 16 - hex.count) + hex)\""
  }
}

/// The candidates a shrink ran, each as a file writes choices.
final class Candidates: @unchecked Sendable {
  var written: [String] = []
}

/// The shrink of what `draws` draws from `start`, as the run shrinks it: each candidate replayed
/// keeping its spans, failing where `fails` says.
func traced<Value>(
  _ draws: @escaping (Source) -> Value, _ start: String, _ fails: @escaping (Value) -> Bool
) async throws -> TraceSummary {
  let candidates = Candidates()
  let first = Source.spanned(try Choices(parsing: start).choices)
  _ = draws(first)
  let shrunk = await shrink(first.typed) { candidate in
    candidates.written.append(Choices(candidate).description)
    let source = Source.spanned(candidate)
    let value = draws(source)
    return fails(value) ? source.typed : nil
  }
  return TraceSummary(
    runs: candidates.written.count, steps: shrunk.steps,
    found: Choices(shrunk.choices.choices).description,
    hash: fnv1a(candidates.written.joined(separator: ";")))
}

/// The shrink of a property's one draw of `domain`.
func from<D: IntoDomain>(
  _ domain: D, _ start: String, _ fails: @escaping (D.Value) -> Bool
) async throws -> TraceSummary {
  try await traced({ source in source.draw(domain, in: .draw) }, start, fails)
}

/// The shrink of a property's two draws of `domain`.
func twoDraws<D: IntoDomain>(
  _ domain: D, _ start: String, _ fails: @escaping (D.Value, D.Value) -> Bool
) async throws -> TraceSummary {
  let draws = { (source: Source) in
    (source.draw(domain, in: .draw), source.draw(domain, in: .draw))
  }
  return try await traced(draws, start) { pair in fails(pair.0, pair.1) }
}
