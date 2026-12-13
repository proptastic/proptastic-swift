/// The coverage a search reads (decisions 66, 69 and 71): the counters of the code under test, and
/// the comparisons it makes, through one interface a test can stand in for. Each input runs between
/// a `reset()` and a `snapshot(into:)`, so the counts are the input's own.
///
/// The counters are the process's, not a task's: every thread running instrumented code moves
/// them, so a search runs one property at a time.
protocol Probes {
  /// How many counters the process has: 0 when it was built without coverage, the sign to run
  /// rounds instead of searching.
  var counters: Int { get }

  /// The branches loaded, the denominator of the branches a search has reached: the counters of
  /// the modules covered, never proptastic's own; every counter where they can't be told apart.
  var loaded: Int { get }

  /// Whether the counters were told apart by module: when they weren't, a count of branches is
  /// every counter's, and says it's the test binary's.
  var attributed: Bool { get }

  /// Sets every counter to 0, before an input runs.
  func reset()

  /// The counts since the last reset into `counts`, one for each counter, those that don't count
  /// at 0, so the features an input reaches are only ever of the code covered (decision 170).
  func snapshot(into counts: inout [UInt8])

  /// Starts keeping the comparisons the code makes, `true`, or stops; either forgets those kept.
  func armCompares(_ armed: Bool)

  /// The comparisons the covered code made since the last take, or since they were armed: the
  /// first 64, in the order made (decision 71).
  func takeCompares() -> [Compare]
}

/// One comparison the instrumented code made: its width in bytes, whether one side was a
/// constant, which the compiler puts first, and both sides.
struct Compare: Equatable, Sendable {
  /// Its width in bytes: 1, 2, 4 or 8.
  let width: Int
  /// Whether `left` is a constant in the code.
  let constant: Bool
  /// The first side.
  let left: UInt64
  /// The second side.
  let right: UInt64
}
