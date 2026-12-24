import Testing

@testable import Proptastic

/// A till with 100 in it, as the model has it: plain, with no lock.
class Till: @unchecked Sendable {
  var left: Int64 = 100

  func pay(_ amount: Int64) -> Bool {
    guard left >= amount else { return false }
    left -= amount
    return true
  }
}

/// A till that's right, its check and its payment under one lock.
private final class Held: Till, @unchecked Sendable {
  let lock = Proptastic.lock("till")

  override func pay(_ amount: Int64) -> Bool {
    lock.withLock { _ in super.pay(amount) }
  }
}

/// A till that pays more than it has, on any number of threads.
private final class Generous: Till, @unchecked Sendable {
  override func pay(_ amount: Int64) -> Bool { true }
}

/// A till that checks under the lock, then pays under it again: a race.
private final class Torn: Till, @unchecked Sendable {
  let lock = Proptastic.lock("till")

  override func pay(_ amount: Int64) -> Bool {
    guard lock.withLock({ _ in left >= amount }) else { return false }
    lock.withLock { _ in left -= amount }
    return true
  }
}

/// Payments out of the till `till` gives, on two threads, each recording whether it paid.
private func paying(_ till: @escaping () -> Till) -> ThreadedProperty<Till> {
  let payments = steps(till)
    .step("pay", integers(Int64.self).atLeast(1).atMost(200)) { till, amount in
      record(till.pay(amount))
    }
  return forAll(payments).threads(2).seed(0x5eed).tries(30)
}

/// What `threaded`, following a plain till, reports.
private func reported(_ threaded: ThreadedProperty<Till>) async -> [String] {
  let reports = Reports()
  await threaded.check(
    reporting: Reporting { text in reports.add(text) }, model: threaded.steps.on { Till() })
  return reports.all
}

@Suite struct ThreadsFollowTests {
  @Test func aTillThatKeepsTheBooksFollowsTheModel() async {
    await paying { Held() }.follows { Till() }
  }

  /// The threads alone can't tell: one at a time, it pays too.
  @Test func aStepWrongOnOneThreadPassesAloneAndFailsOnTheModel() async throws {
    #expect(await failures(paying { Generous() }).isEmpty)
    let failure = try #require(await reported(paying { Generous() }).first)
    #expect(
      failure.hasPrefix(
        """
        no order of the steps, one at a time on the model, gives what they saw
          they saw:       first: pay(101) → true
          on the model:   pay(101) → false
          not a race: one at a time, the code gives these answers too, and the model doesn't
        """), "\(failure)")
  }

  @Test func aStepTheModelRefusesIsAnIssueOfTheRunningTest() async {
    await withKnownIssue {
      await paying { Generous() }.follows { Till() }
    } matching: { issue in
      issue.comments.first?.rawValue.contains("on the model:   pay(101) → false") == true
    }
  }

  @Test func aPassSaysItFollowedTheModelOnlyWhereItDid() async {
    let held = paying { Held() }
    let told = { (model: Steps<Till>?) async in
      let lines = Reports()
      await held.check(reporting: Reporting(say: { _ in }, tell: lines.add), model: model)
      return lines.all.joined(separator: "\n")
    }
    #expect(await told(held.steps.on { Till() }).contains("on the code and on the model"))
    let alone = await told(nil)
    #expect(alone.contains("one at a time") && !alone.contains("on the model"), "\(alone)")
  }

  @Test func aRaceIsStillSaidAsARace() async throws {
    let failure = try #require(await reported(paying { Torn() }).first)
    #expect(
      failure.hasPrefix("no order of the threads' steps, one at a time, gives what they saw"),
      "\(failure)")
  }

  /// Each thread's steps in a task of their own, a suspension inside each.
  @Test func stepsThatAwaitFollowTheModelToo() async throws {
    let awaiting = { (till: @escaping () -> Till) in
      forAll(
        steps(till)
          .step("pay", integers(Int64.self).atLeast(1).atMost(200)) { till, amount in
            await Task.yield()
            record(till.pay(amount))
          }
      )
      .threads(2).seed(0x5eed).tries(30)
    }
    #expect(await reported(awaiting { Held() }).isEmpty)
    let failure = try #require(await reported(awaiting { Generous() }).first)
    #expect(failure.contains("on the model:   pay(101) → false"), "\(failure)")
  }

  @Test func theModelTakesTheFirstStepsFirstAndInTheirOrder() async throws {
    let pay = { (amount: Int64) in step("pay", amount) }
    let pinned = paying { Generous() }.tries(0)
      .example(first([pay(70), pay(20)]), thread([pay(5)]), thread([pay(30)]))
    let failure = try #require(await reported(pinned).first)
    #expect(
      failure.contains(
        """
          they saw:       first: pay(70) → true, pay(20) → true
                          thread 1: pay(5) → true
                          thread 2: pay(30) → true
        """), "\(failure)")
    #expect(
      failure.contains(
        "pay(70) → true, then pay(20) → true, then pay(5) → true, then pay(30) → false"),
      "\(failure)")
  }

  /// A model says its state its own way: only the steps' answers are its to give, not the state.
  @Test func theStateAModelEndsInIsNotCompared() throws {
    let adding = steps { Counted(0) }.step("add") { counted in counted.add() }
    let run = try adding.pinned([thread([step("add")]), thread([step("add")])], on: 2)
    #expect(try adding.play(run, following: adding.on { Counted(7) }) > 0)
  }

  @Test func aPassSaysItFitsTheModelToo() {
    let fits = "each fits an order of its steps, one at a time"
    let said = [false, true].map { followed in
      let searched = Searched(on: 2, holding: [], followed: followed)
      searched.add(Bound(bound: 2, schedules: 3))
      return searched.claim(random: 1, pointed: Pointed(), explain: false)
    }
    #expect(said.allSatisfy { claim in claim.contains(fits) })
    #expect(
      said.map { claim in claim.contains(fits + ", on the code and on the model") }
        == [false, true])
  }
}

/// A count under a lock, equal to another by its value.
private final class Counted: Equatable, @unchecked Sendable {
  let lock = Proptastic.lock("count")
  private var count: Int

  init(_ count: Int) { self.count = count }

  func add() { lock.withLock { _ in count += 1 } }

  static func == (one: Counted, other: Counted) -> Bool { one.count == other.count }
}
