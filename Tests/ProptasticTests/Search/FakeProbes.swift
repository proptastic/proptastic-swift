@testable import Proptastic

/// Coverage a test makes by hand, for searches run without an instrumented build: a check calls
/// `hit` where instrumented code would bump a counter, and `compared` where it would compare with
/// a constant. Each test has its own, as Swift Testing runs tests at once.
final class FakeProbes: Probes, @unchecked Sendable {
  /// How many counters it has: 0 is a build without coverage.
  let counters: Int
  /// How many of them are loaded, the denominator of the branches reached.
  let loaded: Int
  let attributed = true
  private var counts: [UInt8]
  private var compares: [Compare] = []
  /// Whether comparisons are kept now.
  private(set) var armed = false
  /// How many times the counters were reset.
  private(set) var resets = 0

  init(counters: Int = 64, loaded: Int = 60) {
    self.counters = counters
    self.loaded = loaded
    counts = Array(repeating: 0, count: counters)
  }

  /// Counts the edge `edge` once, wrapping at 256 as the compiler's counters do.
  func hit(_ edge: Int) {
    counts[edge] &+= 1
  }

  /// A comparison a byte wide of `value` with the constant `constant`, kept while armed.
  func compared(_ constant: UInt64, _ value: UInt64) {
    if armed { compares.append(Compare(width: 1, constant: true, left: constant, right: value)) }
  }

  func reset() {
    resets += 1
    counts = Array(repeating: 0, count: counters)
  }

  func snapshot(into counts: inout [UInt8]) {
    counts = self.counts
  }

  /// As the probes' does: armed or not, the comparisons kept so far are forgotten.
  func armCompares(_ armed: Bool) {
    compares = []
    self.armed = armed
  }

  func takeCompares() -> [Compare] {
    defer { compares = [] }
    return compares
  }
}

/// A search's plan from `seed`, making at most `tries`, reading `probes`.
func plan(_ probes: FakeProbes, seed: UInt64 = 3, tries: Int?) -> Search.Plan {
  Search.Plan(seed: seed, budget: nil, most: tries, probes: probes)
}

/// How a search of `plan` ended, running `check` on lists of bytes, from `seeds`' choices.
func searched(
  _ plan: Search.Plan, from seeds: [String] = [], _ check: @escaping ([UInt8]) throws -> Void
) async throws -> Search.Ended {
  var search = Search(plan)
  let seeds = try seeds.map(choices)
  return await search.run(from: seeds) { source, comparing, _ in
    let bytes = source.draw(lists(integers(UInt8.self)))
    return ending { try comparing.during { try check(bytes) } }
  }
}

/// How `check` ended: passed, discarded by `assume`, or failed with what it threw.
func ending(_ check: () throws -> Void) -> Ending {
  do {
    try check()
    return .passed
  } catch is Discarded {
    return .discarded(by: "assume")
  } catch {
    return .failed(Fault(message: "\(error)", kind: .thrown(type: "")))
  }
}

/// What a check throws when it finds the bug.
struct Planted: Error, CustomStringConvertible {
  let description: String
}
