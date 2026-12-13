import Testing

@testable import Proptastic

/// The lengths `domain` draws from each of `choices`.
private func drawn(_ domain: Durations, _ choices: String...) throws -> [Duration] {
  try choices.map { text in try replayed(domain, text).value }
}

private let max = UInt64.max

@Suite struct DurationsTests {
  @Test func aLengthDrawsItsSecondsFromZeroOutThenAFraction() throws {
    #expect(try replayed(durations(), "") == (.zero, "0/0 0/12685939199 0/1"))
    #expect(
      try drawn(durations(), "0 1", "0 2", "0 1 1 7", "0 \(max)", "0 12685939197 1 \(max)")
        == [
          .seconds(1), .seconds(-1), .seconds(1) + .nanoseconds(7),
          .seconds(-6_342_969_600) + .nanoseconds(1),
          .seconds(6_342_969_599) + .nanoseconds(999_999_999),
        ])
  }

  @Test func theEdgesAreEachEitherWayTheShortestFirst() throws {
    #expect(
      try drawn(durations(), "1 0", "1 1", "1 2", "1 3", "1 4", "1 5", "1 7", "1 9", "1 10")
        == [
          .zero, .nanoseconds(1), .nanoseconds(-1), .seconds(1), .seconds(-1), .seconds(82_800),
          .seconds(86_400), .seconds(90_000), .seconds(-90_000),
        ])
    #expect(
      durations().atLeast(.zero).atMost(.seconds(86_400)).edges == [
        0, 1, 1_000_000_000, 82_800_000_000_000, 86_400_000_000_000,
      ])
    #expect(
      try replayed(durations().atLeast(.seconds(2)).atMost(.seconds(3)), "").choices == "0/1 0/1")
  }

  @Test func boundsAreTakenToTheNanosecondWithin() throws {
    let half = Duration(secondsComponent: 0, attosecondsComponent: 500_000_000)
    #expect(try drawn(durations().atLeast(half), "") == [.nanoseconds(1)])
    #expect(try drawn(durations().atMost(.zero - half), "") == [.seconds(-1)])
    #expect(try drawn(durations().greaterThan(.seconds(5)), "") == [.seconds(5) + .nanoseconds(1)])
    #expect(try drawn(durations().lessThan(.seconds(-5)), "") == [.seconds(-6)])
    #expect(try drawn(durations().greaterThan(half), "") == [.nanoseconds(1)])
    #expect(
      try drawn(durations().lessThan(half), "0 \(max)") == [
        .seconds(-6_342_969_600) + .nanoseconds(1)
      ])
    let longest = Duration.seconds(Int64.max) + .nanoseconds(999_999_999)
    let far = durations().atLeast(.seconds(Int64.max - 1)).atMost(longest)
    #expect(try drawn(far, "1 1 \(max)") == [longest])
    let least = durations().atLeast(.seconds(Int64.min)).atMost(.seconds(Int64.min))
    #expect(try drawn(least, "") == [.seconds(Int64.min)])
    #expect(refusal(durations().atLeast(.seconds(Int64.max - 1))) != nil)
  }

  @Test func aLengthIsWrittenAsSwiftWritesIt() {
    #expect(sourceText(of: .seconds(5)) == ".seconds(5)")
    #expect(sourceText(of: .milliseconds(1_500)) == ".nanoseconds(1500000000)")
    #expect(sourceText(of: .seconds(-1)) == ".seconds(-1)")
    let half = Duration(secondsComponent: 0, attosecondsComponent: 500_000_000)
    #expect(sourceText(of: half) == "\(half)")
    #expect(durations().atLeast(.seconds(5)).written.said == "durations().atLeast(.seconds(5))")
    #expect(
      durations().greaterThan(.seconds(5)).lessThan(.seconds(9)).atMost(.seconds(8)).written.said
        == "durations().greaterThan(.seconds(5)).lessThan(.seconds(9)).atMost(.seconds(8))")
  }

  @Test func aStepIsAWholeNumberOfNanosecondsUpToADay() {
    #expect(GridStep(.seconds(900)).nanos == 900_000_000_000)
    #expect(GridStep(.seconds(86_400)).nanos == nanosPerDay)
    #expect(GridStep(.seconds(86_401)).nanos == 0)
    #expect(GridStep(.zero).nanos == 0)
    #expect(GridStep(.seconds(-1)).nanos == 0)
    #expect(GridStep(.nanoseconds(1)).nanos == 1)
    #expect(GridStep(Duration(secondsComponent: 0, attosecondsComponent: 1_500_000_000)).nanos == 0)
  }

  @Test func aRangeWithNoLengthIsRefused() {
    #expect(
      refusal(durations().atLeast(.seconds(2)).atMost(.seconds(1))) == """
        proptastic: durations().atLeast(.seconds(2)).atMost(.seconds(1)) has no values, because \
        \(Duration.seconds(2)) is after \(Duration.seconds(1)).
        Swap the bounds, or drop one.
        """)
    let refused = durations().atLeast(.seconds(2)).atMost(.seconds(1))
    #expect(refusal(refused.atMost(.seconds(9))) == refusal(refused))
    #expect(refusal(durations().atLeast(.seconds(2)).atMost(.seconds(2))) == nil)
  }

  @Test func aFractionIsHeldToTheBoundsOnTheirSeconds() throws {
    let toFiveAndAHalf = durations().atLeast(.zero).atMost(.milliseconds(5_500))
    #expect(try drawn(toFiveAndAHalf, "0 10 1 \(max)") == [.milliseconds(5_500)])
    #expect(
      try drawn(durations().greaterThan(.seconds(5)), "0 0 1 \(max)") == [
        .seconds(5) + .nanoseconds(999_999_999)
      ])
    #expect(try replayed(durations().atLeast(.seconds(5)).atMost(.seconds(5)), "").choices == "0/0")
    #expect(try replayed(durations(), "1 99") == (.seconds(-90_000), "1/1 10/10"))
  }
}
