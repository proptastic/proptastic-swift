import Testing

@testable import Proptastic

/// The steps of a buffer that breaks at its ninth item, as an enum's cases, drawn by hand as
/// `@Arbitrary` would draw it.
enum BufferStep: CaseIterable, Arbitrary {
  case put, take, peek, size, clear

  static func arbitrary(from source: Source, byType: ByType) -> BufferStep {
    byType.oneOf(
      BufferStep.self, from: source,
      allCases.map { step in Variant(holds: { _ in }, draw: { _, _ in step }) })
  }

  static func holds(_ parts: inout Parts) {
    parts.cases(allCases.count)
  }
}

/// A quarter of the runs leave some steps out, so a buffer only `put` fills comes to be full
/// (decision 222).
@Suite struct SwarmTests {
  /// A source at random from `seed`, its run of steps started.
  private func started(_ seed: Int) -> Source {
    let source = Source.random(UInt64(seed))
    source.startSwarm()
    return source
  }

  /// The steps, of `count`, that a run of 200 from `seed` picks.
  private func picked(_ seed: Int, of count: Int) -> Set<Int> {
    let source = started(seed)
    return Set((0..<200).map { _ in source.step(of: count) })
  }

  @Test func threeRunsInFourKeepEveryStep() {
    let whole = (0..<2_000).count { seed in picked(seed, of: 6).count == 6 }
    // Three quarters, and the 1 in 64 of the rest whose coins all fell one way.
    #expect((1_440..<1_580).contains(whole))
  }

  @Test func theFourthKeepsEachAsACoinFallsAndOneAtLeast() {
    let runs = (0..<4_000).map { seed in picked(seed, of: 3) }
    #expect(Set(runs).count == 7, "every set of steps but none")
    // Of 8 falls, three keep one step, and the one that keeps none is given one: half the quarter.
    #expect((420..<580).contains(runs.count { run in run.count == 1 }))
  }

  @Test func noStepIsPickedMoreForWhereItIsDeclared() {
    var times = Array(repeating: 0, count: 12)
    for seed in 0..<12_000 {
      let source = started(seed)
      for _ in 0..<8 { times[source.step(of: 12)] += 1 }
    }
    #expect(times.allSatisfy { each in (7_500..<8_500).contains(each) }, "\(times)")
  }

  @Test func aRunReplaysWhateverItLeftOut() {
    func steps(_ source: Source) -> [Int] {
      source.startSwarm()
      return (0..<20).map { _ in source.step(of: 5) }
    }
    for seed in 0..<200 {
      let source = Source.random(UInt64(seed))
      let drawn = steps(source)
      #expect(source.choices.choices.allSatisfy { choice in choice.bound == 4 })
      #expect(steps(Source.replay(source.choices)) == drawn)
    }
  }

  @Test func aStepGivenAsAValuePicksAmongTheCasesKeptByTheirWeights() {
    let weights: [UInt64] = [1, 4, 1]
    var alone = 0
    var middle = 0
    for seed in 0..<2_000 {
      let source = started(seed)
      let picks = (0..<100).map { _ in
        source.drawingStep(cases: 3) { source.pick(among: 3) { at in weights[at] } }
      }
      #expect(picks.allSatisfy { pick in pick <= 5 })
      let middles = picks.count { pick in (1...4).contains(pick) }
      if middles == 0 || middles == 100 { alone += 1 } else { middle += middles }
    }
    // The middle case alone, or left out: 2 and 3 of 8 falls, and the fall that keeps none, in
    // a quarter of the runs.
    #expect((280..<410).contains(alone))
    // With others, 4 in 6 of its picks, or 4 in 5 beside one of them.
    #expect((0.66..<0.72).contains(Double(middle) / Double(100 * (2_000 - alone))))
  }

  /// How many of 200 seeds `pick` picks fewer than `all` cases from.
  private func narrowed(of all: Int, _ pick: (Source) -> UInt64) -> Int {
    (0..<200).count { seed in
      let source = started(seed)
      return Set((0..<200).map { _ in pick(source) }).count < all
    }
  }

  @Test func onlyAStepsFirstPickAmongCasesLeavesAnyOut() {
    let inner = narrowed(of: 2) { source in
      source.drawingStep(cases: 2) {
        _ = source.pick(among: 2) { _ in 1 }
        return source.pick(among: 2) { _ in 1 }
      }
    }
    #expect(inner == 0)
    let after = narrowed(of: 2) { source in
      source.drawingStep(cases: 2) {}
      return source.pick(among: 2) { _ in 1 }
    }
    #expect(after == 0)
  }

  @Test func aStepOfOneCaseLeavesNoneOfWhatItHoldsOut() {
    let inside = narrowed(of: 2) { source in
      source.drawingStep(cases: 1) { source.pick(among: 2) { _ in 1 } }
    }
    #expect(inside == 0)
  }

  @Test func aPickOfOneCaseIsntTheSteps() {
    let afterIt = narrowed(of: 2) { source in
      source.drawingStep(cases: 2) {
        _ = source.pick(among: 1) { _ in 1 }
        return source.pick(among: 2) { _ in 1 }
      }
    }
    #expect(afterIt > 0)
  }

  @Test func casesThatChangeFromStepToStepArePickedFromAll() {
    for seed in 0..<200 {
      let source = started(seed)
      _ = source.drawingStep(cases: 2) { source.pick(among: 2) { _ in 1 } }
      let picks = (0..<200).map { _ in
        source.drawingStep(cases: 3) { source.pick(among: 3) { _ in 1 } }
      }
      #expect(Set(picks).count == 3, "seed \(seed)")
    }
  }

  @Test func casesTooHeavyToCountArePickedFromAll() {
    let heavy: UInt64 = (1 << 32) + 1
    let few = narrowed(of: 2) { source in
      source.drawingStep(cases: 2) { source.pick(among: 2) { _ in heavy } } < heavy ? 0 : 1
    }
    #expect(few == 0)
  }

  @Test func casesAsHeavyAsCanBeCountedAreLeftOut() {
    let most = UInt64(Int32.max)
    let few = narrowed(of: 2) { source in
      source.drawingStep(cases: 2) { source.pick(among: 2) { _ in most } } < most ? 0 : 1
    }
    #expect(few > 0)
  }

  /// Whether `steps`, taken in order, put 9 more than are taken.
  private func overflows(_ steps: [BufferStep]) -> Bool {
    var held = 0
    for step in steps {
      switch step {
      case .put: held += 1
      case .take: held = max(held - 1, 0)
      case .clear: held = 0
      case .peek, .size: break
      }
      if held > 8 { return true }
    }
    return false
  }

  /// Whether each of 20 seeds draws a run that fills the buffer in the 2,500 tries five steps make:
  /// with every step in every run, one comes up about once in 20,000.
  private func fills(_ steps: Steps<Int>, _ step: (DrawnStep<Int>) -> BufferStep) -> Bool {
    let domain = StepsDomain(steps: steps)
    return (0..<20).allSatisfy { seed in
      (0..<2_500).contains { run in
        let script = domain.draw(.random(UInt64(seed * 10_000 + run)))
        return overflows(script.steps.map(step))
      }
    }
  }

  @Test func namedStepsFillABuffer() {
    var named = steps { 0 }
    for step in BufferStep.allCases { named = named.step("\(step)") { _ in } }
    #expect(fills(named) { drawn in BufferStep.allCases[drawn.kind] })
  }

  @Test func stepsGivenAsValuesFillABuffer() {
    let derived = steps({ 0 }, any(BufferStep.self), take: { _, _ in })
    #expect(fills(derived) { drawn in drawn.arguments[0] as? BufferStep ?? .size })
    let listed = steps({ 0 }, elements(BufferStep.allCases), take: { _, _ in })
    #expect(fills(listed) { drawn in drawn.arguments[0] as? BufferStep ?? .size })
  }

  /// Only steps are left out: a named step's argument is drawn from all its values in every run.
  @Test func aNamedStepsArgumentsAreDrawnFromAll() {
    let named = steps { 0 }.step("put", elements(["a", "b"])) { _, _ in }.step("take") { _ in }
    let domain = StepsDomain(steps: named)
    let long = (0..<20_000).map { seed in
      domain.draw(.random(UInt64(seed))).steps.filter { step in step.kind == 0 }
        .compactMap { step in step.arguments[0] as? String }
    }.filter { items in items.count >= 10 }
    let alike = long.count { items in Set(items).count == 1 }
    // Ten draws of two values come out alike once in 512; were one left out, once in six or so.
    #expect(long.count > 200 && alike * 50 < long.count, "\(alike) of \(long.count)")
  }

  /// How many of 2,000 runs on threads, each drawn by `draw`, take six steps or more, all alike:
  /// picked from all six kinds, such a run comes up about once in 8,000.
  private func alike(_ draw: (Steps<Tally>, Source) -> Threaded<Tally>) -> Int {
    var six = steps { Tally() }
    for name in ["a", "b", "c", "d", "e", "f"] { six = six.step(name) { _ in } }
    return (0..<2_000).count { seed in
      let run = draw(six, .random(UInt64(seed)))
      let kinds = ([run.first] + run.threads).joined().map(\.kind)
      return kinds.count >= 6 && Set(kinds).count == 1
    }
  }

  @Test func aRunOnThreadsLeavesStepsOutToo() {
    let few = alike { steps, source in ThreadsDomain(steps: steps, count: 2).draw(source) }
    #expect(few > 5, "\(few)")
  }

  @Test func soDoesOneDrawnAsItsFirstStepsAreTaken() {
    let few = alike { steps, source in
      let run = Threaded<Tally>(lent: source, count: 2)
      _ = steps.scheduled(run, Explorer(bound: 0))
      return run
    }
    #expect(few > 5, "\(few)")
  }
}
