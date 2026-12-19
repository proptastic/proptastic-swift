import Foundation
import Testing

/// Counts this try under `label` if `condition` holds: a failure prints the shares under its
/// report, and a passing run prints them with `PROPTASTIC_STATISTICS=on` (decision 23). Outside a
/// property's try it does nothing.
///
/// ```swift
/// await forAll(lists(integers(Int.self))).check { list in
///   classify(list.isEmpty, "empty")
///   classify(list.count > 5, "long")
///   #expect(list.sorted().count == list.count)
/// }
/// ```
public func classify(_ condition: Bool, _ label: String) {
  Marks.current?.mark(label, condition)
}

/// Counts this try under `label` if `condition` holds, as `classify` does, and asks that at least
/// `percent` of the tries hold it: `require(10, basket.count >= 20, "a full basket")`. The run
/// draws more tries while it can't tell, up to 64 times as many; fails, with no counterexample,
/// once the label is surely rarer; and says the coverage is incomplete when it still can't tell
/// (decisions 45 and 107).
///
/// `percent` is above 0 and at most 100, and one label asks for one share: anything else fails
/// the try, saying so.
///
/// ```swift
/// await forAll(lists(integers(Int.self))).check { basket in
///   require(10, basket.count >= 5, "five or more")
///   #expect(basket.sorted().count == basket.count)
/// }
/// ```
public func require(
  _ percent: Double, _ condition: Bool, _ label: String,
  sourceLocation: SourceLocation = #_sourceLocation
) {
  guard percent > 0, percent <= 100 else {
    let refused = "needs a percent above 0 and at most 100, not \(Marks.written(percent))"
    Issue.record(
      Comment(rawValue: "proptastic: require(…) " + refused), sourceLocation: sourceLocation)
    return
  }
  guard let marks = Marks.current else { return }
  marks.mark(label, condition)
  if let before = marks.ask(percent, of: label) {
    let twice =
      "asked for \"\(label)\" at \(Marks.written(before))% and at \(Marks.written(percent))%: "
      + "one share for each label"
    Issue.record(
      Comment(rawValue: "proptastic: require(…) " + twice), sourceLocation: sourceLocation)
  }
}

/// What the try that's running marks with `classify` and `require`, and the shares `require` has
/// asked of the run so far. Shared with the try's own task and any it starts, so a lock keeps it
/// whole.
final class Marks: @unchecked Sendable {
  /// The marks of the try running in this task, if it's one the run counts.
  @TaskLocal static var current: Marks?

  private let lock = NSLock()
  private var labels: [(label: String, held: Bool)] = []
  private var shares: [(label: String, percent: Double)]

  /// A try's marks, `asked` the shares the run's tries before it asked.
  init(asked: [(label: String, percent: Double)]) {
    shares = asked
  }

  /// `label` marked, held if it held at any mark this try.
  func mark(_ label: String, _ condition: Bool) {
    lock.withLock {
      if let at = labels.firstIndex(where: { marked in marked.label == label }) {
        labels[at].held = labels[at].held || condition
      } else {
        labels.append((label, condition))
      }
    }
  }

  /// Asks for `percent` of the tries to hold `label`: the share asked before, if another was.
  func ask(_ percent: Double, of label: String) -> Double? {
    lock.withLock {
      guard let before = shares.first(where: { asked in asked.label == label }) else {
        shares.append((label, percent))
        return nil
      }
      return before.percent == percent ? nil : before.percent
    }
  }

  /// The labels marked, each with whether it held, in the order first marked.
  var marked: [(label: String, held: Bool)] { lock.withLock { labels } }

  /// The shares asked, this try's after the run's before it, in the order asked.
  var asked: [(label: String, percent: Double)] { lock.withLock { shares } }

  /// A percent as `require` says it: `10`, `2.5`, as Java and Rust write it.
  static func written(_ percent: Double) -> String {
    if percent.isNaN { return "NaN" }
    if percent == percent.rounded(), abs(percent) < 1e18 { return String(Int64(percent)) }
    return "\(percent)"
  }
}
