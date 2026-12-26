import Testing

@testable import Proptastic

/// An order that fitted `fitted` and stopped at `stopped`.
func order(_ fitted: [String], _ stopped: String) -> OrderTried {
  OrderTried(fitted: fitted, stopped: stopped)
}

/// The overlap sentence for calls of one `add` a thread, each over its `times` and recording 1,
/// its focus on `focus`.
func overlapped(_ times: [ClosedRange<Int>], focus: Int? = nil) throws -> String {
  let calls = times.enumerated().map { thread, times in call(thread, times, 1) }
  return overlap(try linearizer(calls), focus: focus)
}

/// The sentence where no two steps overlapped, whole.
let noneOverlapped = """
  no two of the threads' steps overlapped, yet run again in that order they ended otherwise: they \
  use something outside their state, such as what every run shares, a clock, a random number or \
  the thread they run on
  """

@Suite struct NoOrderTests {
  @Test func theOverlapNamedIsOneStepInsideAnotherElseOneAcrossIt() throws {
    #expect(
      try overlapped([0...5, 1...2, 3...4])
        == "thread 1's add() → 1 began before thread 2's add() and ended after it")
    #expect(
      try overlapped([0...5, 1...2, 3...4], focus: 2)
        == "thread 1's add() → 1 began before thread 3's add() and ended after it")
    #expect(
      try overlapped([1...2, 0...5])
        == "thread 2's add() → 1 began before thread 1's add() and ended after it")
    #expect(
      try overlapped([0...2, 1...3])
        == "thread 1's add() → 1 began before thread 2's add() and ended while it ran")
    #expect(
      try overlapped([1...3, 0...2])
        == "thread 2's add() → 1 began before thread 1's add() and ended while it ran")
    #expect(try overlapped([0...1, 2...3]) == noneOverlapped)
    #expect(try overlapped([0...1, 2...3], focus: 1) == noneOverlapped)
    #expect(try overlapped([0...5, 0...2]) == noneOverlapped)
    #expect(
      try overlapped([0...5, 1...5])
        == "thread 1's add() → 1 began before thread 2's add() and ended while it ran")
    #expect(try overlapped([0...2, 2...3]) == noneOverlapped)
    #expect(
      try overlapped([1...8, 2...3, 0...9])
        == "thread 1's add() → 1 began before thread 2's add() and ended after it")
  }

  @Test func eachThreadsStepsAreSaidInItsOrderWithTheirNumbers() throws {
    let threaded = try adds().pinned(
      [thread([step("add"), step("add")]), thread([step("add")])], on: 2)
    var second = call(0, 4...5, 3)
    second = Call(thread: 0, number: 2, start: 4, end: 5, took: second.took)
    let calls = [call(1, 1...2, 1), call(0, 0...3, 2), second]
    let search = Linearizer(adds(), threaded, Scheduled(calls: calls, state: Tally(), pool: Pool()))
    #expect(sawByThread(search) == ["thread 1: add() → 2, add() → 3", "thread 2: add() → 1"])
    #expect(
      overlap(search, focus: nil)
        == "thread 1's add() → 2 (step 1) began before thread 2's add() and ended after it")
  }

  @Test func theReasonSaysWhatTheThreadsSawAndEachOrderTried() throws {
    let search = try linearizer([call(0, 0...3, 1), call(1, 1...2, 1)])
    _ = try search.check()
    #expect(
      noOrder(search, focus: 1, width: 100) == """
        no order of the threads' steps, one at a time, gives what they saw
          they saw:       thread 1: add() → 1
                          thread 2: add() → 1
          one at a time:  add() → 1, then add() → 2
          thread 1's add() → 1 began before thread 2's add() and ended after it
        """)
    #expect(
      noOrder(search, focus: 1, width: 42) == """
        no order of the threads' steps, one at a time, gives what they saw
          they saw:       thread 1: add() → 1
                          thread 2: add() → 1
          one at a time:  add() → 1,
                            then add() → 2
          thread 1's add() → 1 began before thread 2's add()
          and ended after it
        """)
  }

  @Test func theOrdersLineUpInColumns() {
    let orders = [
      order(["withdraw(100) → true"], "withdraw(1) → false"),
      order(["withdraw(1) → true"], "withdraw(100) → false"),
    ]
    #expect(
      listed(orders, tried: 2, room: 80) == [
        "withdraw(100) → true, then withdraw(1) → false",
        "withdraw(1) → true,   then withdraw(100) → false",
      ])
  }

  @Test func ordersTooWideBreakBeforeEachThen() {
    let orders = [order(["withdraw(100) → true", "withdraw(2) → true"], "withdraw(1) → false")]
    #expect(
      listed(orders, tried: 1, room: 30) == [
        "withdraw(100) → true,", "  then withdraw(2) → true,", "  then withdraw(1) → false",
      ])
  }

  @Test func pastFourOrdersTheFurthestAreShownAndTheRestCounted() {
    let orders = (0..<6).map { index in order(Array(repeating: "a", count: index % 3), "b\(index)")
    }
    let shown = furthest(orders)
    #expect(shown.map(\.fitted.count) == [2, 2, 1, 1])
    #expect(shown[0] == orders[2] && shown[2] == orders[1])
    #expect(
      listed(shown, tried: orders.count, room: 200).last == "2 more orders tried, none further")
    #expect(listed(shown, tried: 5, room: 200).last == "1 more order tried, none further")
  }

  @Test func aLabelsValuesLineUpUnderItsFirst() {
    #expect(
      keyed("they saw:", ["a", "b"], key: 16) == ["  they saw:       a", "                  b"])
  }

  @Test func aLineAsWideAsTheRoomIsntBroken() {
    let orders = [order(["ab"], "cd")]
    #expect(listed(orders, tried: 1, room: 11) == ["ab, then cd"])
    #expect(listed(orders, tried: 1, room: 10) == ["ab,", "  then cd"])
    let padded = [order(["a"], "x"), order(["bbb"], "y")]
    #expect(listed(padded, tried: 2, room: 11) == ["a,   then x", "bbb, then y"])
    #expect(listed(padded, tried: 2, room: 10) == ["a, then x", "bbb,", "  then y"])
    let oneWide = [order(["a"], "x"), order(["b"], "a long end")]
    #expect(listed(oneWide, tried: 2, room: 12) == ["a, then x", "b,", "  then a long end"])
    let row = pieces(order(["ab", "cd"], "ef"))
    #expect(broken(row, room: 12) == ["ab, then cd,", "  then ef"])
    #expect(broken(row, room: 11) == ["ab,", "  then cd,", "  then ef"])
    #expect(broken(pieces(order(["a wide step"], "x")), room: 3) == ["a wide step,", "  then x"])
  }

  @Test func aColumnIsAsWideAsItsWidestPartWithMoreAfter() {
    let rows = [pieces(order(["a"], "a long ending")), pieces(order(["bb", "c"], "d"))]
    #expect(aligned(rows) == ["a,  then a long ending", "bb, then c, then d"])
  }

  @Test func aSentenceTooWideBreaksBeforeItsEnding() {
    let sentence = "thread 1's a began before thread 2's b and ended after it"
    #expect(wrapped(sentence, width: 100) == ["  " + sentence])
    let exact = sentence.count + 2
    #expect(wrapped(sentence, width: exact) == ["  " + sentence])
    #expect(
      wrapped(sentence, width: exact - 1) == [
        "  thread 1's a began before thread 2's b", "  and ended after it",
      ])
    #expect(wrapped("no two overlapped", width: 5) == ["  no", "  two", "  overlapped"])
  }

  @Test func anInvariantBrokenPartwayNeedsNothingOutsideTheState() throws {
    let steps = adds().invariant("not one") { tally in tally.total != 1 }
    let search = try linearizer([call(0, 0...1, 1), call(1, 2...3, 2)], steps: steps)
    let closest = try search.check()
    #expect(closest?.got == "broke invariant \"not one\"")
    let said = noOrder(search, focus: closest?.call, width: 100)
    #expect(said.hasSuffix("\n  no two of the threads' steps overlapped"), "\(said)")
  }

  @Test func aSentenceWithNoAndToBreakAtFoldsBetweenWords() {
    let exact = noneOverlapped.count + 2
    #expect(wrapped(noneOverlapped, width: exact) == ["  " + noneOverlapped])
    #expect(wrapped(noneOverlapped, width: exact - 1).count == 2)
    #expect(
      wrapped(noneOverlapped, width: 82) == [
        "  no two of the threads' steps overlapped, yet run again in that order they ended",
        "  otherwise: they use something outside their state, such as what every run",
        "  shares, a clock, a random number or the thread they run on",
      ])
    #expect(wrapped("a b c", width: 5) == ["  a b", "  c"])
  }
}
