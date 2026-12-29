import Testing

@testable import Proptastic

/// A step of one choice in 0 to 2.
private func drew(_ value: UInt64) -> [Choice] { [Choice(value: value, bound: 2)] }

/// A graph of a run sent to the start, which it may go on from.
private func following(most: Int, now: @escaping () -> Double = { 0 }) -> StateGraph {
  let graph = StateGraph(most: most, now: now)
  graph.follow(0, lead: 0, goesOn: true)
  return graph
}

extension StateGraph {
  /// A step drew `value`, and led to `to`: whether the run goes on.
  @discardableResult
  fileprivate func on(_ value: UInt64, to: Int, marked: Bool = false) -> Bool {
    stepped(drew(value), from: 0, marked: { marked }, place: { _ in to }) != nil
  }
}

/// What a search over every state keeps of what its runs found, and how it follows one.
@Suite struct StateGraphTests {
  @Test func aWalkGoesOnUntilItMarksALabelOrTheRunsAreSpent() {
    #expect(following(most: 9).on(0, to: 1))
    #expect(!following(most: 9).on(0, to: 1, marked: true))
    #expect(!following(most: 1).on(0, to: 1))
  }

  @Test func aWalkGoesOnForASecond() {
    for (took, goesOn) in [(1.0, true), (1.001, false)] {
      var now = 7.0
      let graph = following(most: 9) { now }
      now += took
      #expect(graph.on(0, to: 1) == goesOn)
    }
  }

  @Test func aWalkTakesAsManyStepsAsARunMay() {
    let graph = following(most: 99)
    for step in 1..<mostSteps { #expect(graph.on(0, to: step)) }
    #expect(!graph.on(0, to: mostSteps))
  }

  @Test func aRunArrivesWhereItsLeadEndsAtTheStateItWasSentTo() {
    /// Whether a run sent to state 1, two steps in, arrived, having been at each of `passing`.
    func arrived(_ passing: Int...) -> Bool {
      let graph = StateGraph(most: 9)
      graph.took(0, drew(0), to: 1)
      graph.follow(1, lead: 2, goesOn: true)
      for state in passing { graph.on(0, to: state) }
      return graph.ended(discarded: nil) == StateGraph.Walked(arrived: true, ways: 0)
    }
    #expect(arrived(0, 1))
    #expect(!arrived(1, 0))
    // It ended before its lead did.
    #expect(!arrived(1))
    #expect(!arrived())
  }

  @Test func aDiscardedDrawIsAWayThatGoesNowhereWhereTheRunHadArrived() {
    let graph = following(most: 9)
    graph.on(0, to: 1)
    let drawn = drew(0) + [Choice(value: 1, bound: 1)] + drew(2)
    #expect(graph.ended(discarded: drawn) == StateGraph.Walked(arrived: true, ways: 2))
    #expect(graph.taken(.init(state: 1, way: 0)) && graph.leads(.init(state: 1, way: 0)) == nil)
    #expect(graph.choices(graph.step(.init(state: 1, way: 0))) == drew(2))
    // On its way there, or told to stop, it took none.
    graph.follow(1, lead: 2, goesOn: true)
    graph.on(0, to: 0)
    #expect(graph.ended(discarded: drawn) == StateGraph.Walked(arrived: false, ways: 0))
    graph.follow(1, lead: 0, goesOn: false)
    #expect(graph.ended(discarded: drawn) == StateGraph.Walked(arrived: true, ways: 0))
    #expect(graph.ended(discarded: drawn) == nil)
    #expect(graph.ways(1) == 1)
  }

  @Test func aWalkStopsAtAStateLeftForAShorterRun() {
    let graph = following(most: 9)
    graph.on(0, to: 1)
    #expect(graph.failed() == 1)
    graph.follow(0, lead: 0, goesOn: true)
    #expect(!graph.on(1, to: 1))
    #expect(graph.ended(discarded: nil) == StateGraph.Walked(arrived: true, ways: 1))
    // Taken by a run straight to it, it's as any other.
    graph.took(1, drew(0), to: 0)
    graph.follow(0, lead: 0, goesOn: true)
    #expect(graph.on(2, to: 1))
  }

  @Test func aRunThatFailedOnItsFirstWayTookNone() {
    let graph = following(most: 9)
    #expect(graph.failed() == 0)
    #expect(graph.failed() == 0)
  }

  @Test func aStepThatDrawsNothingIsAWayToo() {
    let graph = StateGraph(most: 9)
    graph.took(0, [], to: 0)
    #expect(graph.steps(0).count == 1)
    #expect(graph.asks(0) == nil)
  }

  @Test func statesThatGoOnAlikeShareTheirSteps() {
    let graph = StateGraph(most: 99)
    for state in 0..<3 {
      for value in 0..<3 { graph.took(state, drew(UInt64(value)), to: state + 1) }
    }
    #expect(graph.steps(0) == [1, 2, 3] && graph.steps(2) == [1, 2, 3])
    #expect(graph.forks.isEmpty)
    // Others after the same step are found again too.
    graph.took(3, drew(1), to: 4)
    graph.took(4, drew(1), to: 5)
    graph.took(5, drew(2), to: 0)
    #expect(graph.steps(3) == [4] && graph.steps(4) == [4] && graph.steps(5) == [5])
    #expect(graph.forks.count == 2)
    #expect(graph.choices(graph.step(.init(state: 1, way: 1))) == drew(1))
    #expect(graph.taken(.init(state: 1, way: 2)) && !graph.taken(.init(state: 1, way: 3)))
    #expect(graph.asks(1) == nil)
    #expect(graph.asks(3)?.map(\.value) == [2])
  }

  @Test func theRunThatTookAWayIsTheOneSentAndTheWaysBeforeIt() {
    let graph = following(most: 9)
    graph.on(0, to: 1)
    graph.on(0, to: 0)
    graph.on(1, to: 1)
    #expect(graph.failed() == 3)
    // The way it failed on is taken by a run straight to it.
    graph.took(0, drew(2), to: 1)
    graph.took(1, drew(1), to: 1)
    func before(_ state: Int, _ way: Int) -> [Int] {
      let (sent, ways) = graph.before(.init(state: state, way: way), order: [0, 1])
      return [sent] + ways.flatMap { way in [way.state, way.way] }
    }
    #expect(before(0, 1) == [0, 0, 0, 1, 0])
    #expect(before(0, 2) == [0])
    #expect(before(1, 1) == [1])
    // No run took it.
    #expect(before(1, 2) == [1])
  }
}
