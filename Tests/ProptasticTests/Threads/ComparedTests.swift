import Foundation
import Testing

@testable import Proptastic

/// A count compared by its value, hashed by it, and shown as `count N`.
final class Counter: @unchecked Sendable, Hashable, CustomStringConvertible {
  private let lock = NSLock()
  private var counted: Int64

  init(_ counted: Int64 = 0) {
    self.counted = counted
  }

  var value: Int64 { lock.withLock { counted } }
  var description: String { "count \(value)" }

  func add() {
    lock.withLock { counted += 1 }
  }

  static func == (one: Counter, other: Counter) -> Bool { one.value == other.value }
  func hash(into hasher: inout Hasher) { hasher.combine(value) }
}

/// A count compared by its value, but with no hash and no text.
final class Unhashed: @unchecked Sendable, Equatable {
  let value: Int

  init(_ value: Int) {
    self.value = value
  }

  static func == (one: Unhashed, other: Unhashed) -> Bool { one.value == other.value }
}

/// Counts from 0, `add` adding one and recording nothing.
func counts() -> Steps<Counter> {
  steps { Counter() }.step("add") { count in count.add() }
}

/// The search over `calls` of one `add` a thread of `counts()`, the threads leaving `left`.
func compared(_ calls: [Call], left: Int64) throws -> Linearizer<Counter> {
  let threaded = try counts().pinned(
    Array(repeating: thread([step("add")]), count: calls.count), on: calls.count)
  return Linearizer(counts(), threaded, Scheduled(calls: calls, state: Counter(left)))
}

/// The first step of `thread`, from `start` to `end`, done.
func done(_ thread: Int, _ times: ClosedRange<Int>) -> Call {
  Call(thread: thread, number: 1, start: times.lowerBound, end: times.upperBound, took: .done)
}

@Suite struct ComparedTests {
  @Test func anEquatableStateIsComparedAndShownByItsText() throws {
    let equal = try #require(Compared(Counter.self))
    #expect(equal.equal(Counter(1), Counter(1)) && !equal.equal(Counter(1), Counter(2)))
    #expect(equal.text(Counter(2)) == "count 2")
    let plain = try #require(Compared(Unhashed.self))
    #expect(plain.text(Unhashed(1)) == "Unhashed (no description)")
    #expect(Compared(Tally.self) == nil)
  }

  @Test func aStateIsVisitedOnceAtAKeyByItsHashElseItsEquality() throws {
    var hashed = Visited<Int, Counter>(Compared(Counter.self))
    let firstVisits = [hashed.insert(0, Counter(1)), hashed.insert(0, Counter(1))]
    let more = [hashed.insert(1, Counter(1)), hashed.insert(0, Counter(2))]
    #expect(firstVisits == [true, false] && more == [true, true])
    var listed = Visited<Int, Unhashed>(Compared(Unhashed.self))
    let plain = [listed.insert(0, Unhashed(1)), listed.insert(0, Unhashed(1)), listed.insert(0, Unhashed(2))]
    #expect(plain == [true, false, true])
    var keys = Visited<Int, Tally>(nil)
    let tallies = [keys.insert(0, Tally()), keys.insert(0, Tally()), keys.insert(1, Tally())]
    #expect(tallies == [true, false, true])
  }

  @Test func comparedStatesMustEndAlike() throws {
    let lost = try compared([done(0, 0...1)], left: 0)
    let closest = try lost.check()
    #expect(closest?.call == nil && closest?.got == "count 1")
    #expect(lost.left == "count 0")
    #expect(try compared([done(0, 0...1)], left: 1).check() == nil)
  }

  @Test func aStateAlreadySearchedFromIsntSearchedAgain() throws {
    let calls = [done(0, 0...5), done(1, 1...4), done(2, 2...3)]
    let lost = try compared(calls, left: 1)
    let closest = try lost.check()
    #expect(closest?.fitted.count == 3 && closest?.got == "count 3")
    let taken = lost.taken
    let again = try lost.tried()
    #expect(again == [OrderTried(fitted: ["add()", "add()", "add()"], stopped: "count 3", ended: true)])
    #expect(taken == 15 && lost.taken == 15)
  }

  @Test func theThreadsLeftWidensTheLabelsOnlyWhenAnOrderEnded() throws {
    let lost = try compared([done(0, 0...1)], left: 0)
    #expect(
      try noOrder(lost, focus: nil, width: 100) == """
        no order of the threads' steps, one at a time, gives what they saw
          they saw:          thread 1: add()
          one at a time:     add(), and the state ends as count 1
          the threads left:  count 0
          no two of the threads' steps overlapped
        """)
  }

  @Test func howAnOrderEndedReadsAfterItsSteps() {
    let text = { (order: OrderTried) in pieces(order).map { piece in piece.before + piece.text }.joined() }
    #expect(text(OrderTried(fitted: [], stopped: "Purse(2)", ended: true)) == "the state ends as Purse(2)")
    #expect(
      text(OrderTried(fitted: ["pay(1)"], stopped: "Purse(2)", ended: true))
        == "pay(1), and the state ends as Purse(2)")
    #expect(
      listed([OrderTried(fitted: ["pay(1)"], stopped: "Purse(2)", ended: true)], tried: 1, room: 10)
        == ["pay(1),", "  and the state ends as Purse(2)"])
  }
}
