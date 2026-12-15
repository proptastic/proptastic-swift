import Testing

@testable import Proptastic

@Suite struct ThreadsTests {
  @Test func eachPartTakesAtMostFiveStepsAndTwoOnAverage() {
    let domain = ThreadsDomain(steps: tallies(), count: 2)
    var steps = 0
    for seed in 0..<40 {
      let run = domain.draw(.random(UInt64(seed)))
      #expect(run.threads.count == 2)
      #expect(([run.first] + run.threads).allSatisfy { part in part.count <= longestPart })
      steps += run.first.count + run.threads.reduce(0) { sum, part in sum + part.count }
    }
    #expect((150...330).contains(steps), "\(steps)")
  }

  @Test func eachStepIsASpanOfItsFlagPartAndPick() throws {
    #expect(
      try spans(ThreadsDomain(steps: tallies(), count: 2), "1/1 1/2 1/1 0/1")
        == "draw[0,4){steps[0,4){step[0,3)}}")
  }

  @Test func aRunWithNoInterleavingIsShownAsItsCounts() throws {
    let run = try tallies().pinned(
      [first([step("drop")]), thread([step("drop"), step("drop")]), thread([])], on: 2)
    #expect(run.description == "1 first, then 2 and 0 steps")
  }

  @Test func aPinIsAFirstThenAThreadForEachThread() async {
    let refused = { (parts: [Part]) in
      do throws(Refused) {
        _ = try tallies().pinned(parts, on: 2)
        return ""
      } catch {
        return error.reason
      }
    }
    #expect(
      refused([thread([]), first([])])
        == "proptastic: first([…]) goes before the thread([…])s, once")
    #expect(
      refused([thread([])])
        == "proptastic: an example of steps on 2 threads is 2 thread([…])s: 1 given")
    #expect(refused([first([]), thread([]), thread([step("pay")])]).contains("no step called"))
    #expect(refused([thread([step("drop")]), thread([])]).isEmpty)
    #expect(refused([first([step("pay")]), thread([]), thread([])]).contains("no step called"))
    let pinned = forAll(tallies()).threads(2).example(thread([]))
    #expect(await failures(pinned.example(thread([]), thread([]))).first == pinned.refusal)
  }

  @Test func threadsAreOneToEightAndPinnedAfterThem() async {
    let refusal = { (count: Int) in await failures(forAll(tallies()).threads(count)) }
    #expect(await refusal(0) == ["proptastic: .threads(n) takes 1 to 8 threads: 0"])
    #expect(await refusal(9) == ["proptastic: .threads(n) takes 1 to 8 threads: 9"])
    let early = forAll(tallies()).example(step("drop")).threads(2)
    #expect(
      await failures(early) == [
        "proptastic: an example of steps on threads is thread([…])s, after .threads(n)"
      ])
    #expect(await failures(forAll(steps { Tally() }).threads(2)).first?.contains("needs") == true)
  }

  @Test func onlyARunWhoseStepsDrawFromWhatItDidIsLeftToItsFirstSchedule() {
    let ahead = forAll(tallies()).threads(1).property.draw(.random(1))
    let dropping = steps { Tally() }
      .step("drop", fromState { (tally: Tally) in 0...tally.total }) { tally, amount in
        tally.add(-amount)
      }
    let lent = forAll(dropping).threads(1).property.draw(.random(1))
    #expect(ahead.lent == nil && lent.lent != nil)
  }

  @Test func aStepOnAThreadWhosePreconditionFailsWhereItsDrawnIsLeftOff() throws {
    let source = Source.replay(
      try Choices(parsing: "1/1 0/1 1/1 1/1 1/1 1/1 1/1 1/1 0/1 0/99 0/1"))
    var parts = RunParts<Tally>(count: 1)
    let drawing = StepDrawing(state: Tally(), pool: Pool())
    let drew = (0..<4).map { _ in
      switch parts.drawn(tallies(), from: source, on: drawing) {
      case .stopped: "stopped"
      case .left: "left"
      case .kept(let step, let part): "\(part): \(step.said.shown.flat)"
      }
    }
    #expect(drew == ["0: drop()", "left", "1: add(1)", "stopped"])
    #expect(parts.parts.map(\.count) == [1, 1])
    // A first step so drawn takes nothing, should its precondition hold where it's taken.
    var tally = Tally()
    #expect(throws: Discarded.self) { try tallies().skipped(1).take(&tally) }
  }

  @Test func aRunDrawsAtMostFiveStepsAPartAndNoFlagPastThem() throws {
    let one = steps { Tally() }.step("drop") { tally in tally.add(-1) }
    let flags = Array(repeating: "1/1 0/1 0/0", count: 15).joined(separator: " ")
    let source = Source.replay(try Choices(parsing: flags))
    let run = ThreadsDomain(steps: one, count: 1).draw(source)
    #expect(run.description == "5 first, then 0 steps" && source.mark == 30)
  }

  @Test func aStepsHandleIsItsRunsOrItsSkippedOrItsMistakeItsFailure() throws {
    let boxes = handles("box", of: Int.self)
    let using = steps { Tally() }.step("use", boxes) { tally, box in tally.add(Int64(box)) }
    let drawn = try #require(using.pinned([step("use", handle("box", 1))]).steps.first)
    let kept = Pool()
    kept.keep(2, as: "box")
    #expect(using.took(drawn, on: Tally(), in: kept) == .done)
    #expect(using.took(drawn, on: Tally(), in: Pool()) == .skipped)
    let mistaken = Pool()
    mistaken.keep("two", as: "box")
    guard case .failed(let fault) = using.took(drawn, on: Tally(), in: mistaken) else {
      Issue.record("not failed")
      return
    }
    #expect(fault.message.contains("hold String"), "\(fault.message)")
  }

  @Test func aFirstStepThatFailsEndsTheRun() async throws {
    let pinned = forAll(tallies()).threads(2).tries(0)
      .example(first([step("add", 1 as Int64), step("add", 60 as Int64)]), thread([]), thread([]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasPrefix(
        "Expectation failed: (amount → 60) <= 50\nstep 2 of the first steps failed: add(60)\n\n"))
    #expect(failure.hasSuffix("  steps:\n    first\n    1. add(1)\n    2. add(60)"), "\(failure)")
  }

  @Test func aFirstStepThatBreaksAnInvariantEndsTheRunWithoutTheSkipped() async throws {
    let pinned = forAll(tallies()).threads(1).tries(0)
      .example(
        first([
          step("drop"), step("add", 50 as Int64), step("add", 50 as Int64), step("add", 1 as Int64),
          step("add", 1 as Int64),
        ]),
        thread([]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.hasPrefix("invariant \"at most 100\" broke after step 3 of the first steps\n"))
    #expect(
      failure.hasSuffix("    first\n    1. add(50)\n    2. add(50)\n    3. add(1)"), "\(failure)")
  }

  @Test func aScheduleThatEndedEarlyFailsKeyedOnWhatWentWrong() throws {
    let run = try tallies().pinned(
      [first([step("drop")]), thread([step("drop")]), thread([step("add", 1 as Int64)])], on: 2)
    let failed = { (ended: Ended) in tallies().failed(ended, of: run, first: [0]) }
    #expect(failed(.stuck("stuck")) == Failing("stuck", key: "stuck"))
    #expect(failed(.error(differently)) == Failing(differently, key: "error"))
    let fault = Fault(message: "too much", kind: .issue(at: nil))
    #expect(
      failed(.failed(thread: 1, number: 1, fault: fault))
        == Failing(fault: fault, line: "step 1 of thread 2 failed: add(1)"))
    #expect(
      failed(.firstFailed(number: 1, fault: fault))
        == Failing(fault: fault, line: "step 1 of the first steps failed: drop()"))
    #expect(
      failed(.firstBroke(number: 1, invariant: 0))
        == Failing(
          "invariant \"at most 100\" broke after step 1 of the first steps",
          key: "invariant at most 100"))
  }

  @Test func aStepTakenEndsAsItWent() throws {
    let tally = Tally()
    let thrower = steps { tally }
      .step("give", integers(Int64.self).atLeast(1).atMost(9)) { tally, amount in
        if amount > 5 { throw TooMuch(cents: amount) }
        try assume(amount > 1)
        tally.add(amount)
      }
      .when { tally in tally.total < 3 }
    let given = { (amount: Int64) in
      try thrower.took(#require(thrower.pinned([step("give", amount)]).steps.first), on: tally)
    }
    #expect(try given(6) == .threw("TooMuch: 6 is too much"))
    #expect(try given(1) == .skipped)
    #expect(try given(3) == .done)
    #expect(try given(2) == .skipped)
    #expect(Took.threw("TooMuch").shown == "threw TooMuch")
    #expect(Took.done.shown == nil)
  }
}

/// The public `check` of steps on threads records its report as an issue of the running test, at
/// the property's line.
@Suite struct ThreadsReportedAsAnIssueTests {
  @Test func aFailureIsAnIssueOfTheRunningTestAtThePropertysLine() async {
    let failing = forAll(tallies(), filePath: outsideAnyPackage).threads(2)
      .example(first([step("add", 60 as Int64)]), thread([]), thread([]))
    let here = SourceLocation(
      fileID: #fileID, filePath: outsideAnyPackage, line: #line - 3, column: 1)
    await withKnownIssue {
      await failing.check()
    } matching: { issue in
      issue.sourceLocation == here
        && issue.comments.first?.rawValue.contains("failed on example 1 of 1") == true
    }
  }
}
