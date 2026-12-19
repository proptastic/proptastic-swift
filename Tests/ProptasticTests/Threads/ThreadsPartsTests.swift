import Foundation
import Testing

@testable import Proptastic

/// A tally steps on threads share, guarded by its lock.
final class Tally: @unchecked Sendable, CustomStringConvertible {
  private let lock = NSLock()
  private var value: Int64 = 0

  var total: Int64 { lock.withLock { value } }
  var description: String { "Tally(\(total))" }

  func add(_ amount: Int64) {
    lock.withLock { value += amount }
  }
}

/// A tally's steps: `add`, refused past 50 by an expectation, and `drop`, taken only when there's
/// something to drop; at most 100 in all.
func tallies() -> Steps<Tally> {
  steps { Tally() }
    .step("add", integers(Int64.self).atLeast(1).atMost(100)) { tally, amount in
      #expect(amount <= 50)
      tally.add(amount)
    }
    .step("drop") { tally in tally.add(-1) }
    .when { tally in tally.total > 0 }
    .invariant("at most 100") { tally in tally.total <= 100 }
}

/// What `threaded`, seeded 0x5eed, reports.
func failures<S>(_ threaded: ThreadedProperty<S>) async -> [String] {
  await reported { reporting in await threaded.seed(0x5eed).check(reporting: reporting) }
}

/// A step as a failure shows it and pins it, both as `text`.
func said(_ text: String) -> Proptastic.Said {
  Proptastic.Said(shown: .text(text), source: .text(text), raw: .text(text))
}

@Suite struct ExplorerTests {
  /// Every schedule `explorer` gives, as the picks made, when each point has `options` threads to
  /// go on with, `points` points deep, the running one first.
  func every(_ bound: Int, options: Int, points: Int) -> [[Int]] {
    var explorer = Explorer(bound: bound)
    var schedules: [[Int]] = []
    repeat {
      schedules.append((0..<points).compactMap { _ in explorer.pick(options, preempts: true) })
    } while explorer.next()
    return schedules
  }

  @Test func noPreemptionIsTheOneScheduleThatNeverSwitches() {
    #expect(every(0, options: 2, points: 3) == [[0, 0, 0]])
  }

  @Test func eachBoundAddsTheSchedulesWithOneMorePreemptionDepthFirst() {
    #expect(every(1, options: 2, points: 3) == [[0, 0, 0], [0, 0, 1], [0, 1, 0], [1, 0, 0]])
    #expect(every(2, options: 2, points: 3).count == 7)
    #expect(every(2, options: 3, points: 2).count == 9)
  }

  @Test func aSwitchThatIsntAPreemptionCostsNothing() {
    var explorer = Explorer(bound: 0)
    var picks: [Int?] = []
    repeat { picks.append(explorer.pick(2, preempts: false)) } while explorer.next()
    #expect(picks == [0, 1])
  }

  @Test func theNextScheduleReplaysThePointsUpToThePickItChanged() {
    var explorer = Explorer(bound: 1)
    #expect(explorer.depth == 0)
    for _ in 0..<3 { _ = explorer.pick(2, preempts: true) }
    let deep = explorer.depth
    let moved = explorer.next()
    let replayed = explorer.depth
    let movedAgain = explorer.next()
    #expect(deep == 3 && moved && replayed == 3 && movedAgain && explorer.depth == 2)
  }

  @Test func aPointWithOtherOptionsThanBeforeIsRefused() {
    var explorer = Explorer(bound: 1)
    let first = [explorer.pick(2, preempts: true), explorer.pick(2, preempts: true)]
    let moved = explorer.next()
    let second = [explorer.pick(2, preempts: true), explorer.pick(3, preempts: true)]
    #expect(first == [0, 0] && moved && second == [0, nil])
  }
}

@Suite struct ControlTests {
  @Test func aPointPicksFromTheThreadsNotDoneTheRunningOneFirst() {
    var control = Control(threads: 3, explorer: Explorer(bound: 1))
    control.done[0] = true
    #expect(control.options(nil) == [1, 2])
    #expect(control.options(2) == [2, 1])
    control.decide(from: nil)
    #expect(control.running == 1)
    #expect(control.moves == 1)
    let moved = control.explorer.next()
    #expect(moved)
    control.decide(from: nil)
    #expect(control.running == 2)
  }

  @Test func goingOnWithAnotherThreadIsAPreemptionOnlyFromOneThatCouldGoOn() {
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    control.decide(from: 0)
    let preempted = control.explorer.next()
    var switched = Control(threads: 2, explorer: Explorer(bound: 0))
    switched.decide(from: nil)
    let free = switched.explorer.next()
    #expect(control.running == 0 && !preempted && free)
  }

  @Test func aPreemptionSaysWhereTheThreadPaused() {
    var control = Control(threads: 2, explorer: Explorer(bound: 1))
    control.run(0, from: nil)
    control.pausedAt = "takes \"London\""
    control.run(0, from: 0)
    #expect(control.events.isEmpty)
    control.pausedAt = "takes \"London\""
    control.run(1, from: 0)
    control.pausedAt = ""
    control.run(0, from: 1)
    #expect(control.events == [.detail(thread: 0, text: "paused before it takes \"London\"")])
    #expect(control.pausedAt.isEmpty)
  }

  @Test func withNoThreadToGoOnTheScheduleIsOver() {
    var control = Control(threads: 1, explorer: Explorer(bound: 0))
    control.done[0] = true
    control.decide(from: nil)
    #expect(control.over && control.ended == nil && control.leftBehind.isEmpty)
    control.end(.stuck("stuck"))
    #expect(control.ended == nil)
  }

  @Test func aPointWithOtherOptionsThanBeforeEndsTheSchedule() {
    var explorer = Explorer(bound: 0)
    _ = explorer.pick(3, preempts: false)
    let moved = explorer.next()
    #expect(moved)
    var control = Control(threads: 2, explorer: explorer)
    control.decide(from: nil)
    #expect(control.ended == .error(differently))
  }

  @Test func aStuckThreadIsTheRunningOne() {
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    control.running = 1
    control.end(.stuck("stuck"))
    #expect(control.leftBehind == [1])
  }

  @Test func onlyTenTenthsTimedOutInARowWithNoMoveAreTheWholeWait() {
    var quiet = Quiet(since: 3)
    var waits: [Bool] = []
    for _ in 0..<20 { waits.append(quiet.forTheWholeWait(3, timedOut: false)) }
    for _ in 0..<9 { waits.append(quiet.forTheWholeWait(3, timedOut: true)) }
    waits.append(quiet.forTheWholeWait(4, timedOut: true))
    for _ in 0..<9 { waits.append(quiet.forTheWholeWait(4, timedOut: true)) }
    #expect(!waits.contains(true))
    let whole = quiet.forTheWholeWait(4, timedOut: true)
    #expect(whole)
  }

  @Test func aWaitIsSaidInSecondsOrMilliseconds() {
    #expect(shownWait(.seconds(10)) == "10 seconds")
    #expect(shownWait(.milliseconds(300)) == "300 ms")
    #expect(shownWait(.milliseconds(1500)) == "1500 ms")
    #expect(seconds(.milliseconds(1500)) == 1.5)
    #expect(
      stuck(1, after: .seconds(10)).hasPrefix("thread 2 didn't come back to proptastic in 10"))
  }
}

@Suite struct InterleavingTests {
  /// Two threads' steps, the second of thread 1 after thread 2's.
  func interleaving() -> Interleaving {
    Interleaving(
      events: [
        .started(thread: 0, number: 1), .detail(thread: 0, text: "paused before it takes"),
        .started(thread: 1, number: 1), .ended(thread: 1, text: "skipped"),
        .started(thread: 0, number: 2),
      ],
      first: [], threads: [[said("approve(100)"), said("take()")], [said("approve(1)")]],
      line: nil, key: nil)
  }

  @Test func eachThreadIsAColumnTimeGoingDown() {
    #expect(
      interleaving().text == """
        thread 1                      thread 2
        1. approve(100)
             paused before it takes
                                      1. approve(1)
                                         → skipped
        2. take()
        """)
  }

  @Test func theFirstStepsAreNumberedAboveTheColumns() {
    var shown = interleaving()
    shown.first = [said("open()"), said("pay(1)")]
    #expect(shown.text.hasPrefix("first\n1. open()\n2. pay(1)\nthread 1 "))
    shown.events = []
    #expect(shown.text == "first\n1. open()\n2. pay(1)")
  }

  @Test func thePinIsAThreadForEachThreadAfterTheFirstSteps() throws {
    var shown = interleaving()
    #expect(
      try #require(shown.source).flat
        == ".example(thread([approve(100), take()]), thread([approve(1)]))")
    #expect(shown.note == typedPins)
    shown.first = [said("open()")]
    #expect(try #require(shown.source).flat.hasPrefix(".example(first([open()]), thread(["))
    shown.threads[1] = [Proptastic.Said(shown: .text("a"), source: nil, raw: .text("a"))]
    #expect(shown.source == nil)
    shown.threads[1] = []
    shown.first = [Proptastic.Said(shown: .text("a"), source: nil, raw: .text("a"))]
    #expect(shown.source == nil)
    shown.first = []
    shown.threads = [[said("a")], []]
    #expect(shown.note == typedPins)
    shown.threads = [
      [Proptastic.Said(shown: .text("a"), source: .text("a"), byName: false, raw: .text("a"))], [],
    ]
    #expect(shown.note.isEmpty)
    let empty = Interleaving(events: [], first: [], threads: [[], []], line: nil, key: nil)
    #expect(empty.source?.flat == ".example(thread([]), thread([]))")
    #expect(empty.note.isEmpty)
  }

  @Test func aTraceOnThreadsIsItsInterleavings() {
    var shown = interleaving()
    shown.line = "step 1 of thread 2 failed: approve(1)"
    shown.key = "stuck"
    let trace = Trace(taken: [], state: nil, ending: .failed, threads: shown)
    #expect(trace.key == "stuck")
    #expect(trace.line == shown.line)
    #expect(trace.text == shown.text)
    #expect(trace.source == shown.source)
    #expect(trace.note == typedPins)
  }
}
