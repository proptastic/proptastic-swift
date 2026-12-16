import Testing

@testable import Proptastic

/// What `runs`, each a bound and its schedules, add up to on `count` threads.
private func searched(
  _ runs: [(bound: Int?, schedules: Int)], on count: Int = 2, holding invariants: [String] = []
) -> Searched {
  let searched = Searched(on: count, holding: invariants)
  for run in runs { searched.add(Bound(bound: run.bound, schedules: run.schedules)) }
  return searched
}

@Suite struct SearchedSchedulesTests {
  @Test func everyRunInOneBoundSaysTheBoundAndTheSchedules() {
    #expect(searched([(1, 3), (1, 4)]).bounds == "every schedule with up to 1 preemption: 7")
    #expect(
      searched(Array(repeating: (2, 1_000), count: 4)).bounds
        == "every schedule with up to 2 preemptions: 4,000")
  }

  @Test func runsCutShortClaimOnlyTheBoundsTheyFinished() {
    let mixed = searched([(2, 80), (1, 900), (2, 70), (nil, 1_000)])
    #expect(
      mixed.bounds
        == "every schedule with up to 2 preemptions on 2 runs, up to 1 on 1 run, "
        + "the first 1,000 schedules on 1 run: 2,050")
    #expect(searched([(nil, 1_000)]).bounds == "the first 1,000 schedules: 1,000")
  }

  @Test func aPassSaysWhatItSearchedAndCheckedThenHowSureItIs() {
    let pass = searched(
      Array(repeating: (2, 48), count: 100), holding: ["never overdrawn", "in \"step\""])
    let pointed = Pointed()
    #expect(
      pass.claim(random: 100, pointed: pointed, explain: false) == """
        passed on 2 threads, 100 runs (every schedule with up to 2 preemptions: 4,800) · no \
        deadlock · held "never overdrawn", "in \\"step\\"" · each fits an order of its steps, one \
        at a time
          how sure: 0 of 100 runs failed, so under 3% of runs drawn this way fail it (95% \
        confidence)
               why: https://docs.proptastic.io/concepts/how-sure-is-a-pass/
        """)
    #expect(
      searched([(0, 1)], on: 1).claim(random: 0, pointed: pointed, explain: false)
        == "passed on 1 thread, 1 run (every schedule with up to 0 preemptions: 1) · no deadlock "
        + "· each fits an order of its steps, one at a time")
    #expect(pass.floor(seed: Seed(1), rerun: nil) == nil)
    #expect(pass.said.isEmpty)
  }

  @Test func anExplainedPassSaysWhatItSearchedInItsLongForm() {
    let pass = searched(Array(repeating: (2, 48), count: 100))
    let explained = pass.claim(random: 100, pointed: Pointed(), explain: true)
    #expect(explained.contains("\n    the schedules: every schedule the first line"))
    #expect(explained.contains("\n    the runs: 100, drawn at random, each a sequence"))
    #expect(!pass.claim(random: 100, pointed: Pointed(), explain: false).contains("the schedules:"))
  }
}
