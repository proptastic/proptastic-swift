import Testing

@testable import Proptastic

/// The long form for 1,000 tries, as the Java edition printed it under `PROPTASTIC_EXPLAIN=1` in
/// the guide "How sure is a pass?", and as Rust's prints it.
private let thousandTries = """
      the tries: 1,000, drawn at random, and none failed. Examples and corpus
        entries were chosen, not drawn, so they aren't counted.
      the bound: if 0.299% of inputs drawn this way failed, all 1,000 tries would
        pass only 5% of the time, and less often if more failed. So, at 95%
        confidence, under 0.299% fail, shown rounded up as 0.3%. That's
        1 - 0.05^(1/1000), about 3/1000: the rule of three.
      drawn this way: from this property's domains, which draw small values and
        each domain's edges most often. The bound says nothing of inputs they
        never draw, nor of how often real use meets any input.
      edge cases: a value outside the domains, or one they seldom draw, may never
        have been tried: widen them, or add it with .edges(…) or .example(…).
      shrinking: only runs after a failure, so it has no part in a pass.
  """

/// The long form for 100 runs on threads, as Rust's edition prints it.
private let hundredRunsOnThreads = """
      the runs: 100, drawn at random, each a sequence of steps for every thread,
        and none failed. Examples and corpus entries were chosen, not drawn, so
        they aren't counted.
      the schedules: every schedule the first line names was run, in a fixed
        order, not drawn: that part is a search, not a sample, so it needs no
        bound. The bound is over the runs.
      the bound: if 2.95% of runs drawn this way failed, all 100 runs would pass
        only 5% of the time, and less often if more failed. So, at 95% confidence,
        under 2.95% fail, shown rounded up as 3%. That's 1 - 0.05^(1/100), about
        3/100: the rule of three.
      drawn this way: steps and their arguments as this property draws them. The
        bound says nothing of sequences it never draws, nor of how often real use
        takes any.
      edge cases: a step or an argument the steps never draw was never tried: the
        counts on the first line say which came up.
      shrinking: only runs after a failure, so it has no part in a pass.
  """

@Suite struct HowSureTests {
  @Test(arguments: [
    (HowSure.bound(100), "3"), (HowSure.bound(30), "9.6"), (0.95, "95"), (0.03, "3"),
    (0.0301, "3.1"), (0.995, "100"), (0.000_123_4, "0.013"), (1.0, "100"), (1e-12, "0.00000000011"),
  ])
  func aBoundIsRoundedUpToTwoFigures(share: Double, written: String) {
    #expect(HowSure.under(share) == written)
  }

  @Test func theLineSaysHowManyTriesAndTheBoundOnTheShareThatFails() {
    let pointed = Pointed()
    #expect(
      HowSure.told(1, pointed: pointed)
        == "\n  how sure: 0 of 1 try failed, so under 95% of inputs drawn this way fail it (95% "
        + "confidence)\n       why: https://docs.proptastic.io/concepts/how-sure-is-a-pass/")
    #expect(
      HowSure.told(1_000, pointed: pointed)
        == "\n  how sure: 0 of 1,000 tries failed, so under 0.3% of inputs drawn this way fail it "
        + "(95% confidence)")
    #expect(HowSure.told(0, pointed: Pointed()).isEmpty)
  }

  @Test func theLongFormIsTheJavaEditionsWordForWord() {
    #expect(HowSure.explained(1_000, of: .tries).joined(separator: "\n") == thousandTries)
    let threaded = HowSure.explained(100, of: .threadedRuns)
    #expect(threaded.joined(separator: "\n") == hundredRunsOnThreads)
  }

  @Test func runsOfStepsSayWhatARunIsAndWhatTheyDraw() {
    let runs = HowSure.explained(100, of: .runs).joined(separator: "\n")
    let first = "    the runs: 100, drawn at random, each a whole sequence of steps, and none\n"
    #expect(runs.hasPrefix(first))
    #expect(!runs.contains("the schedules:") && !runs.contains("inputs"))
    #expect(runs.contains("all 100 runs would pass"))
    #expect(runs.contains("    drawn this way: steps and their arguments as this property draws"))
    #expect(runs.contains("    edge cases: a step or an argument the steps never draw"))
  }

  @Test func oneTryIsTheOneAndTooFewForTheRuleOfThree() {
    let one = HowSure.explained(1, of: .tries).joined(separator: " ")
    #expect(one.contains("the one try would pass") && one.contains("1 - 0.05^(1/1)."))
    #expect(!one.contains("rule of three"))
    let nineteen = HowSure.explained(19, of: .runs).joined(separator: " ")
    #expect(nineteen.contains("all 19 runs") && !nineteen.contains("rule of three"))
    let twenty = HowSure.explained(20, of: .tries).joined(separator: " ")
    #expect(twenty.contains("0.05^(1/20), about") && twenty.contains("3/20: the rule of three."))
  }

  @Test func theLongFormFollowsTheLineBeforeTheWhyLine() {
    let told = HowSure.told(1_000, pointed: Pointed(), explain: true)
    #expect(
      told == "\n  how sure: 0 of 1,000 tries failed, so under 0.3% of inputs drawn this way fail "
        + "it (95% confidence)\n" + thousandTries
        + "\n       why: https://docs.proptastic.io/concepts/how-sure-is-a-pass/")
    #expect(HowSure.told(0, pointed: Pointed(), explain: true).isEmpty)
  }

  @Test(arguments: [
    (581.0 / 6_400, "9.08"), (0.1, "10"), (0.029513, "2.95"), (1.0, "100"), (0.0, "0"),
    (1.0 / 400, "0.25"), (0.000_02, "0.002"), (0.999_99, "100"), (0.1875, "18.8"),
  ])
  func anExactShareIsThreeFiguresRoundedHalfUp(share: Double, written: String) {
    #expect(HowSure.exact(share) == written)
  }

  @Test func aFactWrapsAtEightyColumnsSixIn() {
    let words = Array(repeating: "word", count: 20).joined(separator: " ")
    let lines = HowSure.fact("key", words)
    #expect(lines.allSatisfy { line in line.count <= 80 } && lines.count == 2)
    #expect(lines[0].count == 78 && lines[1] == "     " + String(repeating: " word", count: 6))
  }
}
