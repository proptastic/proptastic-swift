import Foundation
import Testing

@testable import Proptastic

/// A score the steps add to.
struct Score {
  var value = 0
}

/// A step of any kind on an account.
private enum Move: Equatable {
  case pay(Int)
  case refund(cents: Int)
  case close
  case open
}

/// Steps adding to a score, `count` of them, each try's start counted in `started`.
func counting(_ count: Int, _ started: Seen) -> Steps<Score> {
  var adding = steps {
    started.add("start")
    return Score()
  }
  for step in 0..<count {
    let by = step + 1
    adding = adding.step("add \(by)") { score in score.value += by }
  }
  return adding
}

/// Each run's steps, as taken, in order: `"add 3 double reset"`.
final class Runs: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []
  func start() { lock.withLock { kept.append("") } }
  func mark(_ step: String) { lock.withLock { kept[kept.count - 1] += " " + step } }
  var all: [String] { lock.withLock { kept } }
}

/// How many tries a stateful property makes unless it says (decision 185): 500 for each step it
/// can take, and at least 1,000, as a bug needs its steps in an order.
@Suite struct StatefulTriesTests {
  /// What `stateful` reports, seeded 0x5eed and checked in `package` under `environment`.
  func checked<S>(
    _ stateful: StatefulProperty<S>, in package: Package, _ environment: [String: String] = [:]
  ) async -> [String] {
    await reported { reporting in
      await stateful.seed(0x5eed).allow("nondeterministic", "it counts its tries").check(
        reporting: reporting, keeping: package.origin, launch: Launch(environment: environment))
    }
  }

  /// How many tries `stateful` started, and how many the manifest says it made.
  func tries<S>(
    _ stateful: (Seen) -> StatefulProperty<S>, _ environment: [String: String] = [:]
  ) async throws -> (started: Int, manifest: Int?) {
    let package = try Package()
    let started = Seen()
    #expect(await checked(stateful(started), in: package, environment) == [])
    return (started.all.count, package.manifest?.only?.tries)
  }

  @Test func aStatefulPropertyMakesFiveHundredTriesForEachStep() async throws {
    let made = try await tries { started in forAll(counting(4, started)) }
    #expect(made.started == 2_000)
    #expect(made.manifest == 2_000)
  }

  @Test func aStatefulPropertyMakesAThousandTriesAtLeast() async throws {
    let made = try await tries { started in forAll(counting(1, started)) }
    #expect(made.started == 1_000)
    #expect(made.manifest == 1_000)
  }

  /// How many tries a stateful test makes whose steps are the values of `domain`.
  func triesOf<D: IntoDomain>(_ domain: D) async throws -> Int {
    try await tries { started in
      let start = {
        started.add("start")
        return Score()
      }
      return forAll(steps(start, domain) { score, _ in score.value += 1 })
    }.started
  }

  @Test func aValueThatIsntOneOfSeveralCasesIsOneStep() async throws {
    #expect(try await triesOf(integers(Int.self).atLeast(0).atMost(3)) == 1_000)
    #expect(try await triesOf(elements("a", "b", "c", "d")) == 1_000)
  }

  @Test func aOneOfAddsUpItsParts() async throws {
    let small = integers(Int.self).atLeast(0).atMost(3)
    let doubled = small.map { number in number * 2 }
    #expect(try await triesOf(oneOf(small, weighted(3, doubled), oneOf(small, small))) == 2_000)
  }

  @Test func elementsCountTheCasesAmongThem() async throws {
    let moves: [Move] = [.pay(1), .pay(2), .refund(cents: 1), .refund(cents: 2), .close, .open]
    #expect(try await triesOf(elements(moves)) == 2_000)
    #expect(cases(of: elements(moves).excluding(.close, .open)) == 2)
  }

  @Test func aDomainMadeFromOneOfSeveralCasesKeepsItsCount() {
    let moves = elements(Move.pay(1), .refund(cents: 1), .close)
    #expect(cases(of: moves.named("move")) == 3)
    #expect(cases(of: moves.filter { _ in true }) == 3)
    #expect(cases(of: oneOf(moves).excluding(.close)) == 3)
    #expect(cases(of: moves.writtenAs { _ in "" }) == 3)
    #expect(cases(of: moves.edges(.close)) == 3)
    #expect(cases(of: weighted(2, moves)) == 3)
    #expect(cases(of: moves.map { _ in 0 }) == 1)
  }

  /// A named step is one, whatever its argument.
  @Test func aNamedStepOfSeveralCasesIsOneStep() async throws {
    let moves = elements(Move.pay(1), .refund(cents: 1), .close)
    let made = try await tries { started in
      forAll(counting(0, started).step("move", moves) { score, _ in score.value += 1 })
    }
    #expect(made.started == 1_000)
  }

  @Test func triesItSaysWin() async throws {
    let made = try await tries { started in forAll(counting(4, started)).tries(7) }
    #expect(made.started == 7)
    #expect(made.manifest == 7)
  }

  @Test func triesBelowTheDefaultWinToo() async throws {
    let made = try await tries { started in forAll(counting(4, started)).tries(0) }
    #expect(made.started == 0)
  }

  @Test func theTriesSettingWinsOverTheStatefulDefault() async throws {
    let made = try await tries(
      { started in forAll(counting(4, started)) }, ["PROPTASTIC_TRIES": "3"])
    #expect(made.started == 3)
    #expect(made.manifest == 3)
  }

  @Test func thePrProfileMakesTheStatefulDefault() async throws {
    let made = try await tries(
      { started in forAll(counting(4, started)) }, ["PROPTASTIC_PROFILE": "pr"])
    #expect(made.started == 2_000)
  }

  @Test func theNightlyProfileMakesTenTimesTheStatefulDefault() async throws {
    let made = try await tries(
      { started in forAll(counting(1, started)) }, ["PROPTASTIC_PROFILE": "nightly"])
    #expect(made.started == 10_000)
  }

  @Test func aPropertyOfValuesStillMakesAHundred() async throws {
    let package = try Package()
    let tried = Seen()
    let property = forAll(Digits()).seed(0x5eed).allow("nondeterministic", "it counts its tries")
    let issues = await reported { reporting in
      await property.check(reporting: reporting, keeping: package.origin) { digit in
        tried.add("\(digit)")
      }
    }
    #expect(issues == [])
    #expect(tried.all.count == 100)
    #expect(package.manifest?.only?.tries == 100)
  }

  /// Steps on threads keep 100 unless they say, as each try runs many schedules; tries said
  /// before `.threads(n)` carry over. Running them is the integration tier's.
  @Test func stepsOnThreadsKeepAHundredUnlessTheySay() {
    #expect(forAll(tallies()).property.byDefault == 1_000)
    let threaded = forAll(tallies()).threads(2).property
    #expect(threaded.tries == nil)
    #expect(threaded.byDefault == 100)
    #expect(forAll(tallies()).tries(7).threads(2).property.tries == 7)
  }

  @Test func theDefaultIsFiveHundredForEachStepAndAThousandAtLeast() {
    #expect(statefulTries(steps: 1) == 1_000)
    #expect(statefulTries(steps: 2) == 1_000)
    #expect(statefulTries(steps: 3) == 1_500)
    #expect(statefulTries(steps: 4) == 2_000)
    #expect(statefulTries(steps: 5) == 2_500)
    #expect(statefulTries(steps: 12) == 6_000)
  }

  /// Each run's steps, as taken, in order: `tries` of them, or the default's when nil.
  func runsDrawn(_ tries: Int?) async -> [String] {
    let runs = Runs()
    let steps = steps {
      runs.start()
      return Score()
    }
    .step("add", integers(Int.self).atLeast(0).atMost(9)) { _, amount in runs.mark("\(amount)") }
    .step("double") { _ in runs.mark("double") }
    .step("reset") { _ in runs.mark("reset") }
    let property = forAll(steps).seed(0x5eed).allow("nondeterministic", "it records its runs")
    let issues = await reported { reporting in
      await (tries.map(property.tries) ?? property).check(reporting: reporting)
    }
    #expect(issues == [])
    return runs.all
  }

  /// A seed draws the same inputs: the first 100 runs of the stateful default are the runs 100
  /// tries drew, so a failure a default run found within 100 tries is found again.
  @Test func theFirstHundredRunsAreTheOnesAHundredTriesDrew() async {
    let hundred = await runsDrawn(100)
    let byDefault = await runsDrawn(nil)
    #expect(hundred.count == 100)
    #expect(byDefault.count == 1_500)
    #expect(Array(byDefault.prefix(100)) == hundred)
  }

  /// The guides' race: three orders of 15 can all pass a check that forgets what's reserved, from
  /// 70 of a limit of 100. A try finds it about once in 300, so the default finds it from every
  /// seed, and 100 tries from fewer than half.
  @Test func theDefaultFindsTheRaceThatAHundredTriesMiss() async {
    let unshrunk = Launch(environment: ["PROPTASTIC_SHRINK": "false"])
    var foundInAHundred = 0
    for seed in UInt64(1)...20 {
      let byDefault = await reported { reporting in
        await forAll(theRace()).seed(seed).check(reporting: reporting, launch: unshrunk)
      }
      #expect(byDefault.count == 1, "seed \(seed)")
      let hundred = await reported { reporting in
        await forAll(theRace()).seed(seed).tries(100).check(reporting: reporting, launch: unshrunk)
      }
      foundInAHundred += hundred.count
    }
    #expect(foundInAHundred < 10)
  }
}

/// Orders on a desk that checks each against its position alone, and the world around it.
struct RaceDesk {
  var position = 70
  var filled = 0
  var placed: Set<String> = []
  var live: Set<String> = []

  mutating func reserve(_ order: String) {
    if placed.insert(order).inserted && position + 15 <= 100 {
      live.insert(order)
    }
  }

  mutating func execute(_ order: String) {
    if live.remove(order) != nil {
      position += 15
      filled += 15
    }
  }
}

/// The race's steps: reserve, execute and crash on orders A, B and C, and time passing.
func theRace() -> Steps<RaceDesk> {
  let orders = elements(["A", "B", "C"])
  return steps { RaceDesk() }
    .step("reserve", orders) { desk, order in desk.reserve(order) }
    .step("execute", orders) { desk, order in desk.execute(order) }
    .step("crash", orders) { desk, order in desk.live.remove(order) }
    .step("time passes") { _ in }
    .invariant("within the limit") { desk in 70 + desk.filled <= 100 }
}
