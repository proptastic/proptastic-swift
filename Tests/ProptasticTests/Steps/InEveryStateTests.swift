import Foundation
import Testing

@testable import Proptastic

/// A state of one number and one flag.
private struct Cell {
  var number = 0
  var flag = false
}

/// A state threads could share.
private final class SharedCount: @unchecked Sendable {
  var count = 0
}

/// `count` switches, each set on or off.
private func switches(_ count: Int) -> Steps<Cell> {
  steps { Cell() }
    .step("set", integers(Int.self).atLeast(0).atMost(count - 1), booleans()) { cell, at, on in
      cell.number = on ? cell.number | 1 << at : cell.number & ~(1 << at)
    }
}

/// Every run a search of `steps`, of at most `most` runs, asks for, made.
private func searched<S>(
  _ steps: Steps<S>, most: Int = mostValues, _ state: @escaping (S) -> some Hashable
) throws -> StateSearch {
  try searched(steps, in: Places(), most: most, state)
}

/// Every run a search of `steps` asks for, made, its states kept in `places`.
private func searched<S>(
  _ steps: Steps<S>, in places: Places, most: Int = mostValues,
  _ state: @escaping (S) -> some Hashable
) throws -> StateSearch {
  var ending = steps
  ending.ending = { ended, taken in places.ended(at: AnyHashable(state(ended)), after: taken) }
  var search = StateSearch(places, most: most)
  while !search.done {
    let source = Source.replay(search.next)
    let script =
      steps.asItGoes ? Script(lent: source) : source.draw(StepsDomain(steps: ending), in: .draw)
    if source.rejected == nil { try ending.play(script) }
    try search.went(source.taken, ended: source.rejected == nil)
  }
  return search
}

/// Why a search of `steps` stopped, as the property `p` says it.
private func stopped<S>(
  _ steps: Steps<S>, most: Int = mostValues, _ state: @escaping (S) -> some Hashable
) -> String {
  do {
    return "it visited every state: " + (try searched(steps, most: most, state)).passed("p")
  } catch let stopped as StateSearch.Stopped {
    return stopped.message("p", width: 100)
  } catch {
    return "\(error)"
  }
}

/// All a desk's next step depends on.
private struct WholeDesk: Hashable {
  let position: Int
  let closed: Int
  let leases: [String: Int]
  let out: [String: Int]
}

/// The lines a check of `stateful` printed, and the issues it reported.
private func told<S>(_ stateful: StatefulProperty<S>, launch: Launch = [:]) async -> (
  lines: [String], issues: [String]
) {
  let (lines, issues) = (Seen(), Seen())
  await stateful.check(reporting: Reporting(say: issues.add, tell: lines.add), launch: launch)
  return (lines.all, issues.all)
}

/// `.inEveryState { … }`: every state a small model reaches (decision 223).
@Suite struct InEveryStateTests {
  @Test func aPassSaysHowManyStatesItVisitedAndHowFarIn() async throws {
    #expect(
      try searched(switches(3), \.number).passed("p")
        == "p passed in every state: 8, the furthest 3 steps in")
    let still = steps { Cell() }.step("look") { _ in }
    #expect(
      try searched(still, \.number).passed("p")
        == "p passed in every state: 1, the furthest 0 steps in")
    let (lines, issues) = await told(forAll(switches(2)).inEveryState(\.number))
    #expect(issues == [])
    #expect(
      lines == [
        "aPassSaysHowManyStatesItVisitedAndHowFarIn() passed in every state: 4, the furthest "
          + "2 steps in"
      ])
  }

  @Test func theFirstFailureTakesTheFewestStepsThereAre() async throws {
    let four = switches(4).invariant("not all on") { cell in cell.number != 0b1111 }
    let failed = try #require(await told(forAll(four).inEveryState(\.number)).issues.first)
    #expect(failed.hasPrefix("invariant \"not all on\" broke after step 4: set("))
  }

  @Test func omnistatewiseIsTheSame() async throws {
    let two = switches(2).invariant("not both on") { cell in cell.number != 0b11 }
    let failed = try #require(await told(forAll(two).omnistatewise(\.number)).issues.first)
    #expect(failed.contains("broke after step 2: set("))
  }

  @Test func aPassDrawsNothingAtRandomAndCountsItsRuns() async throws {
    let package = try Package()
    await forAll(switches(2)).inEveryState(\.number).check(
      reporting: Reporting { _ in }, keeping: package.origin, launch: [:])
    let event = try package.event()
    // Two runs of no steps; four ways on from each of four states; then four from each of the
    // thirteen other runs that reached one.
    #expect(event["tries"] as? Int == 2 + 4 * 4 + 13 * 4)
    #expect(event["howSure"] == nil)
  }

  @Test func aModelWithNoEndFailsAndSaysHowFarItGot() async {
    let adds = steps { Cell() }
      .step("add", integers(Int.self).atLeast(0).atMost(9)) { cell, by in cell.number += by }
    #expect(
      stopped(adds, most: 200, \.number) == """
        p failed: 200 runs didn't reach every state
          states so far: 28
           the furthest: 3 steps in
          ! bound what the steps draw or how far the state can go, leave out of .inEveryState { … } \
        what no step depends on, allow more with .limit(…), or take it off to sample runs
        """)
    let slow = steps { Cell() }.step("add") { cell in cell.number += 1 }
    #expect(
      stopped(slow, \.number).hasPrefix(
        """
        p failed: the 50 steps a run may take didn't reach every state
          states so far: 51

        """))
    let (lines, issues) = await told(forAll(slow).inEveryState(\.number))
    #expect(lines == [])
    #expect(issues.count == 1)
    #expect(issues.allSatisfy { said in said.contains("failed: the 50 steps a run may take") })
  }

  @Test func aBudgetThatRunsOutPassesOnTheStatesSoFar() async {
    let (issues, lines) = (Seen(), Seen())
    await Stopwatch.$current.withValue(Ticking().stopwatch) {
      await forAll(switches(3)).inEveryState(\.number).check(
        reporting: Reporting(say: issues.add, warn: lines.add),
        launch: ["PROPTASTIC_BUDGET": "2s"])
    }
    #expect(issues.all == [])
    #expect(lines.all.count == 1)
    #expect(
      lines.all.allSatisfy { line in
        line.contains(" passed in 1 state so far, before its budget of 2s ran out")
      })
  }

  @Test func aBudgetSpentOnTheLastRunDidntRunOutBeforeIt() async {
    let (looks, issues, warned, lines) = (SharedCount(), Seen(), Seen(), Seen())
    // Two runs of no steps, one that looks, and one that looks again after it, the third look.
    let look = steps { Cell() }.step("look") { _ in looks.count += 1 }
    let stopwatch = Stopwatch { { looks.count < 3 ? .zero : .seconds(10) } }
    await Stopwatch.$current.withValue(stopwatch) {
      await forAll(look).inEveryState(\.number).check(
        reporting: Reporting(say: issues.add, tell: lines.add, warn: warned.add),
        launch: ["PROPTASTIC_BUDGET": "2s"])
    }
    #expect(looks.count == 3)
    #expect((issues.all + warned.all) == [])
    #expect(lines.all.count == 1)
  }

  @Test func aCorpusEntryRunsFirstAndIsNoneOfTheSearchs() async throws {
    let package = try Package()
    let kept = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.InEveryStateTests/aCorpusEntryRunsFirstAndIsNoneOfTheSearchs()",
      shape: String(reflecting: Steps<Cell>.self))
    try kept.add(try Choices(parsing: "1/1 0/0 1/1 1/1 0/1"), input: "set(1, true)")
    let (ends, lines) = (Seen(), Seen())
    let property = forAll(switches(2)).inEveryState { cell in
      ends.add("\(cell.number)")
      return cell.number
    }
    await property.check(
      reporting: Reporting(say: { _ in }, tell: lines.add), keeping: package.origin)
    #expect(ends.all.prefix(4) == ["2", "0", "0", "0"])
    #expect(lines.all.count == 1)
    #expect(lines.all.allSatisfy { line in line.contains(" passed in every state: 4,") })
  }

  @Test func aTryAfterACorpusEntryIsTheSearchsThoughItsDrawIsDiscarded() async throws {
    let lines = Seen()
    let tries = try await named { package, look in
      let kept = Corpus(
        root: package.root.appendingPathComponent(".proptastic/corpus"),
        key: "ProptasticTests.InEveryStateTests/"
          + "aTryAfterACorpusEntryIsTheSearchsThoughItsDrawIsDiscarded()",
        shape: String(reflecting: Steps<Cell>.self))
      _ = try? kept.add(Choices([]), input: "no steps")
      // More draws are turned down than runs made: nine of the ten there are.
      let nines = domain { (source: Source) -> Int in
        let number = source.draw(integers(Int.self).atLeast(0).atMost(9))
        if number < 9 { source.reject(by: "a filter") }
        return number
      }
      let sets = steps { Cell() }.step("set", nines) { cell, number in cell.number = number }
        .invariant("looks") { _ in
          look()
          return true
        }
      await forAll(sets).inEveryState(\.number).seed(1).check(
        reporting: Reporting(say: { _ in }, tell: lines.add), keeping: package.origin, launch: [:])
    }
    let none = Trying.choices(Choices([]))
    #expect(tries.prefix(3) == [.random(seed: Seed(1), index: 0), none, none])
    #expect(lines.all.count == 1)
    #expect(lines.all.allSatisfy { line in line.contains(" passed in every state: 2,") })
  }

  @Test func howOftenALabelCameUpIsExact() async {
    // Two of the four runs look: too few to be sure of, were they drawn at random.
    let look = steps { Cell() }.step("look") { _ in require(10, true, "looked") }
    let (lines, issues) = await told(
      forAll(look).inEveryState(\.number), launch: ["PROPTASTIC_INCOMPLETE": "fail"])
    #expect(issues == [])
    #expect(lines.count == 1)
  }

  @Test func aFailureInTheLongestRunIsSaidBeforeTheLimitItReached() async throws {
    let count = steps { Cell() }
      .step("add", booleans()) { cell, on in
        cell.flag = on && cell.number == 49
        cell.number += 1
      }
      .invariant("keeps going") { cell in !cell.flag }
    let failed = try #require(await told(forAll(count).inEveryState(\.number)).issues.first)
    #expect(failed.contains("broke after step 50: add(true)"))
  }

  @Test func aSearchThatRunsOutBetweenStatesStopsThere() {
    let count = steps { Cell() }.step("add") { cell in cell.number += 1 }
    // Two runs of no steps, and one for each state after the first.
    #expect(stopped(count, most: 10, \.number).contains("states so far: 9\n"))
    #expect(stopped(count, most: 2, \.number).contains("states so far: 1\n"))
  }

  @Test func aRunOfTheMostStepsEndsWithoutSayingSo() throws {
    // The furthest state is 49 steps in, so the runs on from it are the longest there are.
    let to49 = steps { Cell() }
      .step("add", booleans()) { cell, _ in cell.number = min(49, cell.number + 1) }
    #expect(
      try searched(to49, \.number).passed("p")
        == "p passed in every state: 50, the furthest 49 steps in")
    let onTrue = steps { Cell() }.step("add", booleans()) { cell, on in cell.number += on ? 1 : 0 }
    #expect(stopped(onTrue, \.number).hasPrefix("p failed: the 50 steps a run may take"))
  }

  @Test func aSecondSearchStartsWithNoStates() throws {
    let places = Places()
    for start in [0, 5] {
      let look = steps { Cell(number: start) }.step("look") { _ in }
      #expect(
        try searched(look, in: places, \.number).passed("p")
          == "p passed in every state: 1, the furthest 0 steps in")
    }
  }

  @Test func aStepThatDrawsSomethingElseIsToldApartThoughBothEndAlike() {
    // Closed, a 0 is followed by 0 or 1 and a 1 by 0 alone; opened, the other way round.
    let pick = steps { Cell() }.step("open") { cell in cell.flag = true }.step(
      "pick",
      fromState { (cell: Cell) in
        domain { (source: Source) -> Int in
          let first = source.draw(integers(Int.self).atLeast(0).atMost(1))
          let most = (first == 1) == cell.flag ? 1 : 0
          _ = source.draw(integers(Int.self).atLeast(0).atMost(most))
          return first
        }
      }
    ) { _, _ in }
    let said = stopped(pick, \.number)
    #expect(said.contains("  one run: no steps, then pick(0) → 0\n"))
    #expect(said.contains("  another: open(), then pick(1) → 0\n"))
  }

  /// Each try the running file named as `check` ran in `package`, which `look` reads as each runs.
  private func named(_ check: (Package, @escaping () -> Void) async -> Void) async throws
    -> [Trying]
  {
    let (package, seen) = (try Package(), Seen())
    let folder = package.dir.appendingPathComponent("running")
    await check(package) {
      let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
      for name in names { seen.add(contents(folder.appendingPathComponent(name)) ?? "") }
    }
    return try seen.all.map { text in try #require(Running(parsing: text)).trying }
  }

  @Test func aTryNoSeedDrawsIsNamedByItsChoices() async throws {
    let values = try await named { package, look in
      await forAll(booleans()).exhaustively()
        .check(reporting: Reporting { _ in }, keeping: package.origin, launch: [:]) { _ in look() }
    }
    #expect(values == [.choices(try choices("0/1")), .choices(try choices("1/1"))])
    let runs = try await named { package, look in
      let press = steps { Cell() }.step("press") { cell in cell.flag.toggle() }
        .invariant("looks") { _ in
          look()
          return true
        }
      await forAll(press).inEveryState(\.flag)
        .check(reporting: Reporting { _ in }, keeping: package.origin, launch: [:])
    }
    // The two runs of no steps, then one that presses: the state at its start, and after it.
    let press = try choices("1/1")
    let none = Trying.choices(Choices([]))
    #expect(runs.prefix(4) == [none, none, .choices(press), .choices(press)])
  }

  @Test func aSearchMakesAsManyRunsAsItsGiven() async throws {
    // Two runs of no steps, and four ways on from each of four states.
    let enough = await told(forAll(switches(2)).inEveryState(\.number).limit(18))
    #expect(enough.issues == [])
    #expect(await told(forAll(switches(2)).inEveryState(\.number).limit(.max)).issues == [])
    let short = await told(forAll(switches(2)).limit(17).inEveryState(\.number))
    let failed = try #require(short.issues.first)
    #expect(failed.contains("failed: 17 runs didn't reach every state"))
    #expect(failed.contains("allow more with .limit(…)"))
  }

  @Test func aLimitNeedsEveryStateAndARun() async {
    let alone =
      "proptastic: .limit(…) is how many runs .inEveryState { … } may take to visit every state: "
      + "add that, or say how many random runs to make with .tries(…)"
    #expect(await told(forAll(switches(2)).limit(9)).issues == [alone])
    let none = await told(forAll(switches(2)).inEveryState(\.number).limit(0))
    #expect(none.issues == ["proptastic: .limit(n) takes at least 1 run: 0"])
    let threads = Seen()
    await forAll(steps { SharedCount() }.step("add") { shelf in shelf.count += 1 })
      .limit(9).threads(2)
      .check(reporting: Reporting(say: threads.add), launch: [:])
    #expect(threads.all == [alone])
  }

  @Test func itTakesNoThreads() async {
    let issues = Seen()
    await forAll(steps { SharedCount() }.step("add") { shelf in shelf.count += 1 })
      .inEveryState(\.count).threads(2)
      .check(reporting: Reporting(say: issues.add), launch: [:])
    #expect(
      issues.all == [
        "proptastic: .inEveryState { … } visits states on one thread: take off .threads(n)"
      ])
  }
}

/// What a search over every state runs, and why it stops.
@Suite struct StateSearchTests {
  @Test func theMostRunsItMakesAreThoseThatVisitAndUpToAHundredThousandThatCompare() {
    #expect(StateSearch.limit(17) == 34)
    #expect(StateSearch.limit(100_000) == 200_000)
    #expect(StateSearch.limit(1_000_000) == 1_100_000)
    #expect(StateSearch.limit(.max) == .max / 1_000 + 100_000)
  }

  @Test func justAsManyRunsAsItMayMakeIsEnough() throws {
    let runs = 2 + 4 * 4
    #expect(try searched(switches(2), most: runs, \.number).done)
    #expect(stopped(switches(2), most: runs - 1, \.number).contains("didn't reach every state"))
  }

  @Test func aStateThatLeavesOutWhatTheNextStepDependsOnFails() {
    // The lamp blows on its third press, which its light doesn't show.
    let lamp = steps { Cell() }.step("press") { cell in
      cell.number = min(3, cell.number + 1)
      cell.flag = !cell.flag && cell.number < 3
    }
    #expect(
      stopped(lamp, \.flag) == """
        p failed: two runs reach one state, then go on differently
            state: false
          one run: no steps, then press() → true
          another: press(), press(), then press() → false
          ! the next step depends on something .inEveryState { … } leaves out: add it
        """)
  }

  @Test func aStepOneRunSkipsOrHasntIsToldApart() {
    // Opening shows nothing, and passing needs it.
    let open = steps { Cell() }.step("open") { cell in cell.flag = true }
    let skips = stopped(
      open.step("pass") { cell in cell.number = 1 }.when { cell in cell.flag }, \.number)
    #expect(skips.contains("  one run: no steps, then skips that step\n"))
    #expect(skips.contains("  another: open(), then pass() → 1\n"))
    func picking(_ most: @escaping (Cell) -> Int) -> String {
      let picks = open.step(
        "pick", fromState { (cell: Cell) in integers(Int.self).atLeast(0).atMost(most(cell)) }
      ) { _, _ in }
      return stopped(picks, \.number)
    }
    let more = picking { cell in cell.flag ? 1 : 0 }
    #expect(more.contains("  one run: no steps, then has no such step to take\n"))
    #expect(more.contains("  another: open(), then pick(1) → 0\n"))
    let fewer = picking { cell in cell.flag ? 0 : 1 }
    #expect(fewer.contains("  one run: no steps, then pick(1) → 0\n"))
    #expect(fewer.contains("  another: open(), then has no such step to take\n"))
  }

  @Test func aFailureOnlyAnotherRunToAStateReachesIsFound() async throws {
    // A third put breaks it, though how many there were isn't in the state.
    let puts = steps { Cell() }
      .step("put") { cell in cell.number += 1 }
      .invariant("holds two") { cell in cell.number < 3 }
    let property = forAll(puts).inEveryState { cell in cell.number > 0 }
    let failed = try #require(await told(property).issues.first)
    #expect(failed.contains("broke after step 3: put()"))
  }

  @Test func aStateUnequalToItselfFailsAtOnce() {
    let still = steps { UUID() }.step("look") { _ in }
    let said = stopped(still) { id in id }
    #expect(said.hasPrefix("p failed: its state at the start isn't equal to itself\n  one run: "))
    #expect(said.hasSuffix("what the next step depends on, and start each run the same"))
  }

  @Test func aDiscardedDrawIsAWayThatGoesNowhere() throws {
    let odd = steps { Cell() }.step(
      "set",
      domain { (source: Source) -> Int in
        let number = source.draw(integers(Int.self).atLeast(0).atMost(3))
        if number % 2 == 0 { source.reject(by: "a filter") }
        return number
      }
    ) { cell, number in cell.number = number }
    #expect(
      try searched(odd, \.number).passed("p")
        == "p passed in every state: 3, the furthest 1 step in")
  }

  @Test func whatADiscardedDrawGoesOnToIsSaid() {
    let picky = steps { Cell() }.step("open") { cell in cell.flag = true }.step(
      "set",
      fromState { (cell: Cell) in
        domain { (source: Source) -> Int in
          if cell.flag { source.reject(by: "a filter") }
          return 0
        }
      }
    ) { _, _ in }
    #expect(
      stopped(picky, \.number).contains(
        "  another: open(), then a step whose draw is discarded\n"))
  }

  @Test func theOtherRunsAreComparedUpToALimit() throws {
    // 8 states by 6 ways are 48 runs, 41 of them to a state seen before; 60 more compare ten.
    #expect(
      try searched(switches(3), most: 60, \.number).passed("p")
        == "p passed in every state: 8, the furthest 3 steps in · 10 of 41 other runs to them "
        + "compared")
  }

  @Test func eachStatesFirstOtherRunIsComparedBeforeAnySecond() throws {
    let order = try searched(switches(3), \.number).toCompare
    #expect(order.prefix(8).map(\.which) == Array(repeating: 0, count: 8))
    #expect(order.prefix(8).map(\.place) == Array(0..<8))
    #expect(order.dropFirst(8).allSatisfy { other in other.which > 0 })
  }

  /// The guides' desk: a reservation held while an order is out, a fill as late as two ticks.
  private struct Desk {
    var position = 70
    var closed = 0
    var leases: [String: Int] = [:]
    var out: [String: Int] = [:]

    var whole: WholeDesk { WholeDesk(position: position, closed: closed, leases: leases, out: out) }
  }

  private func ticked(_ left: [String: Int]) -> [String: Int] {
    left.mapValues { ticks in ticks - 1 }.filter { _, ticks in ticks > 0 }
  }

  /// The desk on three orders, closed after it reopens for as long as an old fill may take when it
  /// `waits`.
  private func desk(waits: Bool) -> Steps<Desk> {
    let orders = elements("A", "B", "C")
    return steps { Desk() }
      .step("reserve", orders) { desk, order in
        let held = desk.position + 15 * desk.leases.count
        guard desk.closed == 0, desk.out[order] == nil, held + 15 <= 100 else { return }
        desk.leases[order] = 3
        desk.out[order] = 2
      }
      .step("execute", orders) { desk, order in
        guard desk.out.removeValue(forKey: order) != nil else { return }
        desk.leases[order] = nil
        desk.position += 15
      }
      .step("tick") { desk in
        desk.closed = max(0, desk.closed - 1)
        desk.leases = ticked(desk.leases)
        desk.out = ticked(desk.out)
      }
      .step("reopen") { desk in
        desk.leases = [:]
        desk.closed = waits ? 3 : 0
      }
      .invariant("within the limit") { desk in desk.position <= 100 }
  }

  @Test func theDeskKeepsItsLimitInEveryStateAndItsReopeningBugIsFound() async throws {
    #expect(
      try searched(desk(waits: true), \.whole).passed("p")
        == "p passed in every state: 90, the furthest 7 steps in")
    let bug = forAll(desk(waits: false)).inEveryState(\.whole)
    let failed = try #require(await told(bug).issues.first)
    #expect(failed.hasPrefix("invariant \"within the limit\" broke after step 7: execute("))
    let without = stopped(desk(waits: true)) { desk in
      WholeDesk(position: desk.position, closed: desk.closed, leases: desk.leases, out: [:])
    }
    #expect(without.contains("two runs reach one state, then go on differently"))
  }
}
