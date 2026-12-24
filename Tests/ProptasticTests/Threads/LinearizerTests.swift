import Testing

@testable import Proptastic

/// A tally from 0, `add` adding one and recording what it left.
func adds() -> Steps<Tally> {
  steps { Tally() }
    .step("add") { tally in
      tally.add(1)
      record(tally.total)
    }
}

/// `threads` threads of one `add` each, pinned.
func run(_ steps: Steps<Tally>, threads: Int) throws -> Threaded<Tally> {
  try steps.pinned(Array(repeating: thread([step("add")]), count: threads), on: threads)
}

/// The first step of `thread`, from `start` to `end`, having recorded `answer`.
func call(_ thread: Int, _ times: ClosedRange<Int>, _ answer: Int64) -> Call {
  Call(
    thread: thread, number: 1, start: times.lowerBound, end: times.upperBound,
    took: .answer(Answer(answer)))
}

/// The search over `calls` of one `add` a thread, of `steps`.
func linearizer(_ calls: [Call], steps: Steps<Tally> = adds()) throws -> Linearizer<Tally> {
  let threaded = try run(steps, threads: calls.count)
  return Linearizer(steps, threaded, Scheduled(calls: calls, state: Tally(), pool: Pool()))
}

@Suite struct LinearizerTests {
  @Test func answersSomeOrderGivesFit() throws {
    let search = try linearizer([call(0, 0...3, 2), call(1, 1...2, 1)])
    #expect(try search.check() == nil)
    #expect(search.said(0) == "add() → 2")
    #expect(search.shown(1) == "add()")
  }

  @Test func theClosestOrderIsTheFirstThatGotFurthest() throws {
    let search = try linearizer([call(0, 0...3, 1), call(1, 1...2, 1)])
    let closest = Closest(fitted: ["add() → 1"], call: 1, got: "2", invariant: nil)
    #expect(try search.check() == closest)
    // Both orders stop at the same text, said once.
    #expect(search.tried == [OrderTried(fitted: ["add() → 1"], stopped: "add() → 2")])
  }

  @Test func aLongerOrderFoundLaterIsCloser() throws {
    let search = try linearizer([call(0, 0...5, 5), call(1, 1...4, 1), call(2, 2...3, 3)])
    let closest = Closest(fitted: ["add() → 1"], call: 0, got: "2", invariant: nil)
    #expect(try search.check() == closest)
  }

  @Test func aStepThatReturnedAsAnotherStartedGoesFirst() throws {
    #expect(try linearizer([call(0, 0...1, 2), call(1, 1...2, 1)]).check() != nil)
  }

  @Test func aStepThatReturnedBeforeAnotherStartedGoesFirst() throws {
    #expect(try linearizer([call(0, 0...2, 2), call(1, 1...3, 1)]).check() == nil)
    let closest = try linearizer([call(0, 0...1, 2), call(1, 2...3, 1)]).check()
    #expect(closest?.fitted.isEmpty == true && closest?.call == 0)
  }

  @Test func aStepOneAtATimeBreaksAnInvariantEndingAsItDid() throws {
    let steps = adds().invariant("at most one") { tally in tally.total <= 1 }
    let closest = try linearizer([call(0, 0...3, 1), call(1, 1...2, 2)], steps: steps).check()
    #expect(closest?.invariant == 0)
    #expect(closest?.got == "broke invariant \"at most one\"")
    let search = try linearizer([call(0, 0...3, 1), call(1, 1...2, 2)], steps: steps)
    #expect(try steps.noOrder(search)?.key == "invariant at most one")
    #expect(
      try adds().noOrder(linearizer([call(0, 0...3, 1), call(1, 1...2, 1)]))?.key == "no order")
  }

  @Test func theFirstStepsAreTakenBeforeEveryOrder() throws {
    let threaded = try adds().pinned([first([step("add")]), thread([step("add")])], on: 1)
    let result = Scheduled(calls: [call(0, 0...1, 2)], state: Tally(), pool: Pool(), first: [0])
    #expect(try Linearizer(adds(), threaded, result).check() == nil)
  }

  @Test func aStepThatRecordsNothingOneAtATimeGetsNothing() throws {
    let silent = steps { Tally() }.step("add") { tally in tally.add(1) }
    let closest = try linearizer([call(0, 0...1, 1)], steps: silent).check()
    #expect(closest == Closest(fitted: [], call: 0, got: "", invariant: nil))
  }

  @Test func aSearchPastItsBudgetGivesUpSayingSo() throws {
    let search = try linearizer([call(0, 0...3, 1), call(1, 1...2, 1)])
    _ = try search.check()
    let taken = search.taken
    let budgeted = { (budget: Int) throws in
      let again = try linearizer([call(0, 0...3, 1), call(1, 1...2, 1)])
      again.budget = budget
      return try again.check()
    }
    #expect(try budgeted(taken)?.call == 1)
    #expect(throws: Unsearchable.self) { try budgeted(taken - 1) }
    #expect(Unsearchable().description == tooMany)
  }

  @Test func aScheduleTooLongToSearchFailsTheTrySayingSo() throws {
    let tallied = steps { Tally() }.step("add") { tally in tally.add(1) }
      .invariant("under 8") { tally in tally.total < 8 }
    let threaded = try tallied.pinned(Array(repeating: thread([step("add")]), count: 8), on: 8)
    let calls = (0..<8).map { thread in
      Call(thread: thread, number: 1, start: thread, end: 8 + thread, took: .done)
    }
    let result = Scheduled(calls: calls, state: Tally(), pool: Pool())
    #expect(throws: Unsearchable.self) { try tallied.judged(result, of: threaded) }
    let model = tallied.on { Tally() }
    #expect(throws: Unsearchable.self) { try tallied.follows(model, result, of: threaded) }
  }

  @Test func whatAStepRecordsOneAtATimeIsForgotten() async throws {
    let checking = steps { Tally() }
      .step("check") { tally in #expect(tally.total == 1) }
      .step("add") { tally in tally.add(1) }
    let threaded = try checking.pinned([thread([step("check")]), thread([step("add")])], on: 2)
    let calls = [
      Call(thread: 0, number: 1, start: 1, end: 3, took: .done),
      Call(thread: 1, number: 1, start: 0, end: 2, took: .done),
    ]
    let search = Linearizer(
      checking, threaded, Scheduled(calls: calls, state: Tally(), pool: Pool()))
    let started = Run.starting(.init(), in: .current, launch: [:], reporting: Reporting { _ in })
    let run = try #require(started)
    #expect(await run.attempt { _ = try search.check() } == .passed)
    #expect(search.tried.map(\.stopped) == ["check() → failed: " + issue])
    #expect(search.said(0) == "check()")
  }
}

/// What a failed `#expect(tally.total == 1)` of a tally of 0 says.
private let issue = "Expectation failed: (tally.total → 0) == 1"

@Suite struct RecordedTests {
  @Test func aStepHearsTheLastItRecordedAndNothingElseDoes() {
    record(1 as Int64)
    let slot = AnswerSlot()
    Recording.$slot.withValue(slot) {
      record(1 as Int64)
      record(2 as Int64)
    }
    #expect(slot.answer?.shown == "2")
    #expect(Recording.slot == nil)
  }

  @Test func answersAreEqualByTheirTypesEquality() {
    #expect(Answer(true) == Answer(true))
    #expect(Answer(true) != Answer(false))
    #expect(Answer(1 as Int64) != Answer(1 as Int32))
    #expect(Answer("al").shown == "\"al\"")
    #expect(Took.answer(Answer(true)).shown == "true")
  }
}

@Suite struct ScheduleClockTests {
  @Test func theClockTicksOnFromZero() {
    var control = Control(threads: 1, explorer: Explorer(bound: 0))
    let ticks = [control.tick(), control.tick()]
    #expect(ticks == [0, 1] && control.clock == 2)
  }
}
