import Foundation
import Testing

@testable import Proptastic

/// A state whose text is its debug description alone.
struct Debugged: CustomDebugStringConvertible {
  var debugDescription: String { "debugged" }
}

/// A value with no source form: a class's.
final class Opaque: CustomStringConvertible {
  var description: String { "opaque" }
}

/// Adds `parts` to `sum`.
func add(_ sum: inout Int8, _ parts: Int8...) {
  sum += parts.reduce(0, +)
}

/// Steps of three to six arguments, each adding its bits to the sum.
func summing() -> Steps<Int8> {
  let bit = integers(Int8.self).atLeast(0).atMost(1)
  let few = steps { Int8(0) }
    .step("three", bit, bit, bit) { sum, b1, b2, b3 in add(&sum, b1, b2, b3) }
    .step("four", bit, bit, bit, bit) { sum, b1, b2, b3, b4 in add(&sum, b1, b2, b3, b4) }
  let more = few.step("five", bit, bit, bit, bit, bit) { sum, b1, b2, b3, b4, b5 in
    add(&sum, b1, b2, b3, b4, b5)
  }
  return more.step("six", bit, bit, bit, bit, bit, bit) { sum, b1, b2, b3, b4, b5, b6 in
    add(&sum, b1, b2, b3, b4, b5, b6)
  }
  .invariant("under 18") { sum in sum < 18 }
}

/// A broken invariant's failure, named `name`, saying `message`.
func brokenFault(_ name: String, _ message: String) -> Fault {
  Fault(
    message: message, kind: .issue(at: nil),
    trace: Trace(taken: [], state: nil, ending: .broke(name)))
}

@Suite struct StepsPartsTests {
  @Test func aMistakeInTheStepsOrAPinIsSaidOnceTheFirstOneSaid() async throws {
    let none = await failures(forAll(steps { Purse() }))
    #expect(none == ["proptastic: steps(…) needs at least one .step(…) to take"])
    let twice = steps { Purse() }.when { _ in true }
      .step("pay", cents()) { _, _ in }.step("pay", cents()) { _, _ in }
    #expect(
      await failures(forAll(twice)) == [
        "proptastic: .when(…) is the precondition of the step before it: put it after a .step(…)"
      ])
    let doubled = steps { Purse() }.step("pay", cents()) { _, _ in }.step("pay") { _ in }
    #expect(
      await failures(forAll(doubled)) == [
        "proptastic: there's a step called \"pay\" already: a pin names a step by its name"
      ])
    let unknown = forAll(purse()).example(step("steal")).example(step("pay", 1))
    #expect(await failures(unknown) == ["proptastic: there's no step called \"steal\""])
  }

  @Test func aPinMustGiveEachArgumentAsTheTypeTheStepTakes() async throws {
    let said = { (pinned: Step) in await failures(forAll(purse()).example(pinned)) }
    let wrong = """
      proptastic: step "pay" takes (Int64), and the example gives (%@): write each argument as \
      its type, such as 1 as Int64
      """
    #expect(await said(step("pay", 1)) == [wrong.replacingOccurrences(of: "%@", with: "Int")])
    #expect(
      await said(step("pay", 1 as Int64, 2 as Int64))
        == [wrong.replacingOccurrences(of: "%@", with: "Int64, Int64")])
    #expect(await said(step("pay")) == [wrong.replacingOccurrences(of: "%@", with: "")])
  }

  @Test func aStepsArgumentWithNoSourceFormPinsTheSeed() async throws {
    let opaque = steps { 0 }
      .step("hold", integers(Int8.self).map { _ in Opaque() }) { count, _ in count += 1 }
      .invariant("holds nothing") { count in count == 0 }
    let report = try await failure(forAll(opaque))
    #expect(
      report.hasSuffix(
        """
          shrunk steps: 1. hold(opaque)    ← 1
                pin it: .seed(0x5eed)  // no source form for this input
                replay: PROPTASTIC_REPLAY=pt1_044a560a_1_z3
        """))
  }

  @Test func anIssueOutsideAnyStepFailsTheRunWithNoTraceOfItsSteps() async throws {
    let watched = steps { Purse() }.step("pay", cents()) { _, _ in }
      .invariant("watched") { _ in
        Issue.record("seen")
        return true
      }
    let report = try await failure(forAll(watched))
    #expect(
      report.hasSuffix(
        """
          shrunk counterexample: 0 steps
                         pin it: .seed(0x5eed)  // no source form for this input
                         replay: PROPTASTIC_REPLAY=pt1_39cd05e8_0
        """))
    let pinned = forAll(watched).tries(0).example(step("pay", 1 as Int64))
    #expect(
      try await failure(pinned).hasSuffix("failed on example 1 of 1\n  counterexample: 1 step"))
  }

  @Test func aStepThatAssumesWhatDoesntHoldIsntListed() async throws {
    let careful = steps { Purse() }
      .step("pay", cents()) { purse, cents in purse.cents += cents }
      .step("spend", cents()) { purse, cents in
        try assume(cents <= purse.cents)
        purse.cents -= cents
      }
      .invariant("at most a dollar") { purse in purse.cents <= 100 }
    let pinned = forAll(careful).tries(0)
      .example(step("spend", 5 as Int64), step("pay", 100 as Int64), step("pay", 1 as Int64))
    #expect(
      try await failure(pinned).hasPrefix(
        "invariant \"at most a dollar\" broke after step 2: pay(1)\n"))
  }

  @Test func aFailuresEventSaysTheStepThatFailedAndPinsTheSteps() async throws {
    let package = try Package()
    let recording = steps { Purse() }
      .step("spend", cents()) { purse, cents in #expect(cents <= purse.cents) }
    _ = await reported { reporting in
      await forAll(recording).seed(0x5eed).check(reporting: reporting, keeping: package.origin)
    }
    let failed = try package.event()
    #expect(failed["assertion"] as? String == "step 1 failed: spend(1)")
    #expect(failed["pin"] as? String == #".example(step("spend", 1 as Int64))"#)
    let counterexample = try #require(failed["counterexample"] as? [String: Any])
    #expect(counterexample["text"] as? String == "1. spend(1)")
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.count == 1)
    #expect(values.first?["text"] as? String == "1. spend(1)")
    #expect(values.first?["name"] is NSNull)
  }

  @Test func aBrokenInvariantsEventSaysItsMessage() async throws {
    let package = try Package()
    _ = await reported { reporting in
      await forAll(purse()).seed(0x5eed).check(reporting: reporting, keeping: package.origin)
    }
    let failed = try package.event()
    #expect(
      failed["assertion"] as? String == #"invariant "never in debt" broke after step 1: spend(1)"#)
  }

  @Test func aBrokenInvariantIsKeyedOnItsNameAlone() {
    let broke = brokenFault("never in debt", "after step 1")
    #expect(broke.same(brokenFault("never in debt", "at the start")))
    #expect(!broke.same(brokenFault("paid in", "after step 1")))
    let issue = Fault(message: "after step 1", kind: .issue(at: nil))
    #expect(!broke.same(issue))
    #expect(!issue.same(broke))
    #expect(broke.lead == "after step 1")
  }

  @Test func theStatesTextIsItsDescriptionWhereItSaysOne() {
    #expect(stateText(Purse()) == nil)
    #expect(stateText(Int64(-1)) == "-1")
    #expect(stateText(Debugged()) == "debugged")
    #expect(stateText("a\u{202e}") == "a\\u{202e}")
  }

  @Test func aStepTakesUpToSixArguments() async throws {
    let one = 1 as Int8
    let pinned = forAll(summing()).tries(0).example(
      step("three", one, one, one), step("four", one, one, one, one),
      step("five", one, one, one, one, one), step("six", one, one, one, one, one, one))
    #expect(
      try await failure(pinned).hasSuffix(
        """
          steps:
            1. three(1, 1, 1)
            2. four(1, 1, 1, 1)
            3. five(1, 1, 1, 1, 1)
            4. six(1, 1, 1, 1, 1, 1)    ← 18
        """))
  }

  @Test func aTryTakesAtMostFiftySteps() throws {
    let every = steps { 0 }.step("count") { count in count += 1 }
    let flags = Array(repeating: "1/1 0/0", count: 60).joined(separator: " ")
    let script = StepsDomain(steps: every).draw(.replay(try Choices(parsing: flags)))
    #expect(script.steps.count == 50)
    #expect(script.description == "50 steps")
  }
}
