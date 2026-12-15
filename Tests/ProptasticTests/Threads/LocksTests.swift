@_spi(Points) import ProptasticSync
import Testing

@testable import Proptastic

@Suite struct LocksTests {
  @Test func aLockIsNamedAsGivenOrByWhereItWasMade() {
    var locks = Locks()
    let given = locks.named(LockName(.given("a \"b\"")))
    let made = locks.named(LockName(.made("Mutex", fileID: "Bank/Account.swift", line: 9)))
    #expect(given == #""a \"b\"""#)
    #expect(made == "Mutex made at Bank/Account.swift:9")
    #expect(LockName(.given("a")).serial != LockName(.given("a")).serial)
  }

  @Test func twoLocksOfOneNameAreNumberedAndEachKeepsItsName() {
    var locks = Locks()
    let london = LockName(.given("London"))
    let again = LockName(.given("London"))
    let paris = LockName(.given("Paris"))
    #expect(locks.named(london) == "\"London\"")
    #expect(locks.named(again) == "\"London\" #2")
    #expect(locks.named(paris) == "\"Paris\"")
    #expect(locks.named(london) == "\"London\"")
  }

  @Test func aLockIsHeldByOneThreadAndLetGoOnlyByIt() {
    var locks = Locks()
    let (london, paris) = (LockName(.given("London")), LockName(.given("Paris")))
    _ = (locks.named(paris), locks.named(london))
    #expect(locks.free(london.serial))
    locks.take(london.serial, by: 1)
    locks.take(paris.serial, by: 1)
    #expect(!locks.free(london.serial))
    #expect(locks.held(by: 1) == "\"Paris\" and \"London\"")
    #expect(locks.held(by: 0) == "nothing")
    let byAnother = locks.letGo(london.serial, by: 0)
    let byHolder = locks.letGo(london.serial, by: 1)
    let again = locks.letGo(london.serial, by: 1)
    #expect(!byAnother && byHolder && !again && locks.free(london.serial))
  }
}

@Suite struct ControlLocksTests {
  let london = LockName(.given("London"))
  let paris = LockName(.given("Paris"))

  @Test func aFreeLockIsTakenAndAHeldOneWaitedFor() {
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    control.running = 0
    #expect(control.taking(london) == "takes \"London\"")
    #expect(control.take(london, by: 0) == .held)
    #expect(control.take(london, by: 1) == nil)
    #expect(control.options(nil) == [0])
    #expect(control.running == 0 && control.moves == 1)
    _ = control.letGo(london, by: 1)
    #expect(control.options(nil) == [0])
    var other = Control(threads: 3, explorer: Explorer(bound: 0))
    _ = (other.take(london, by: 0), other.take(paris, by: 2))
    _ = (other.take(paris, by: 1), other.take(london, by: 0))
    _ = other.letGo(london, by: 0)
    #expect(other.waits[1]?.name == "\"Paris\"")
    _ = control.letGo(london, by: 0)
    #expect(control.options(nil) == [0, 1])
    #expect(control.take(london, by: 1) == .held)
    #expect(
      control.events == [
        .held(thread: 0, verb: "locks", lock: "\"London\""),
        .detail(thread: 1, text: "waits for \"London\""),
        .held(thread: 0, verb: "unlocks", lock: "\"London\""),
        .held(thread: 1, verb: "locks", lock: "\"London\""),
      ])
  }

  @Test func aTryTakesAFreeLockAndNeverWaits() {
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    #expect(control.trying(london) == "tries to take \"London\"")
    #expect(control.tryTake(london, by: 0) == .held)
    #expect(control.tryTake(london, by: 1) == .busy)
    #expect(control.events == [.held(thread: 0, verb: "locks", lock: "\"London\"")])
  }

  @Test func noThreadAbleToGoOnAndSomeNotDoneIsADeadlockSayingWhatEachWaitsFor() {
    var control = Control(threads: 3, explorer: Explorer(bound: 0))
    control.done[2] = true
    _ = (control.take(london, by: 0), control.take(paris, by: 1))
    _ = control.take(paris, by: 0)
    #expect(!control.over)
    _ = control.take(london, by: 1)
    #expect(
      control.ended
        == .deadlock(
          "deadlock: thread 1 holds \"London\", waits for \"Paris\"; thread 2 holds \"Paris\", "
            + "waits for \"London\""))
    var alone = Control(threads: 1, explorer: Explorer(bound: 0))
    _ = (alone.take(london, by: 0), alone.take(london, by: 0))
    #expect(alone.ended == .deadlock("deadlock: thread 1 holds \"London\", waits for \"London\""))
  }

  @Test func onceTheScheduleIsOverEveryLockIsGivenAndNoneHeld() {
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    #expect(control.take(london, by: 0) == .held)
    control.end(.error("over"))
    #expect(control.take(london, by: 1) == .over)
    #expect(control.tryTake(london, by: 1) == .over)
    _ = control.letGo(london, by: 0)
    #expect(control.events == [.held(thread: 0, verb: "locks", lock: "\"London\"")])
  }

  @Test func onceOverTheThreadsInAStepFinishItInTurnRoundFromTheRunningOne() {
    var control = Control(threads: 4, explorer: Explorer(bound: 0))
    control.inStep = [true, false, true, true]
    control.running = 2
    control.end(.error("over"))
    #expect(control.running == 3 && !control.finished && control.leftBehind.isEmpty)
    control.handOn(after: 3)
    #expect(control.running == 0)
    control.inStep[0] = false
    control.handOn(after: 0)
    #expect(control.running == 2)
    control.handOn(after: 2)
    #expect(control.running == 3)
    control.inStep = [false, false, false, false]
    let moves = control.moves
    control.handOn(after: 3)
    #expect(control.running == nil && control.finished && control.moves == moves + 1)
    var none = Control(threads: 3, explorer: Explorer(bound: 0))
    none.inStep = [false, true, true]
    none.end(nil)
    #expect(none.running == 1)
  }

  @Test func aThreadThatDoesntComeBackLeavesThoseInAStepForGood() {
    var control = Control(threads: 3, explorer: Explorer(bound: 0))
    control.inStep = [true, true, false]
    control.running = 1
    control.leave(after: .seconds(1))
    #expect(control.ended == .stuck(stuck(1, after: .seconds(1))))
    #expect(control.finished && control.leftBehind == [0, 1])
    var draining = Control(threads: 2, explorer: Explorer(bound: 0))
    draining.inStep = [true, true]
    draining.end(.error("over"))
    draining.running = nil
    draining.leave(after: .seconds(1))
    #expect(draining.ended == .error("over") && draining.leftBehind == [0, 1])
  }
}

@Suite struct LetGoTests {
  @Test func onceOverALetGoSaysWhetherTheThreadHeldItThen() {
    let london = LockName(.given("London"))
    let paris = LockName(.given("Paris"))
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    _ = control.take(london, by: 0)
    let notHeld = control.letGo(paris, by: 0)
    control.end(.error("over"))
    let held = control.letGo(london, by: 0)
    let byAnother = control.letGo(london, by: 1)
    #expect(!notHeld && held && !byAnother)
  }
}

@Suite struct CompactedTests {
  @Test func onlyATakeIsJoinedToTheLetGoAfterIt() {
    let events: [Move] = [
      .held(thread: 0, verb: "unlocks", lock: "\"a\""),
      .held(thread: 0, verb: "unlocks", lock: "\"a\""),
    ]
    #expect(compacted(events) == [events[0], .detail(thread: 0, text: "unlocks")])
  }

  @Test func aLockTakenAndLetGoAtOnceIsOneLineAndOneLockIsNamedOnce() {
    let events: [Move] = [
      .held(thread: 0, verb: "locks", lock: "\"a\""),
      .held(thread: 0, verb: "unlocks", lock: "\"a\""),
      .held(thread: 1, verb: "locks", lock: "\"a\""),
      .started(thread: 1, number: 2),
      .held(thread: 1, verb: "unlocks", lock: "\"a\""),
      .held(thread: 0, verb: "locks", lock: "\"a\""),
      .held(thread: 1, verb: "unlocks", lock: "\"a\""),
    ]
    #expect(
      compacted(events) == [
        .held(thread: 0, verb: "locks and unlocks", lock: "\"a\""),
        .held(thread: 1, verb: "locks", lock: "\"a\""),
        .started(thread: 1, number: 2),
        .detail(thread: 1, text: "unlocks"),
        .detail(thread: 0, text: "locks"),
        .detail(thread: 1, text: "unlocks"),
      ])
  }

  @Test func withTwoLocksEveryLineNamesItsLock() {
    let events: [Move] = [
      .held(thread: 0, verb: "locks", lock: "\"a\""),
      .held(thread: 0, verb: "locks", lock: "\"b\""),
      .held(thread: 0, verb: "unlocks", lock: "\"a\""),
    ]
    #expect(compacted(events) == events)
  }

  @Test func aLockIsShownUnderItsStep() {
    let shown = Interleaving(
      events: [
        .started(thread: 0, number: 1), .held(thread: 0, verb: "locks", lock: "\"London\""),
        .detail(thread: 0, text: "paused before it takes \"NewYork\""),
        .started(thread: 1, number: 1), .held(thread: 1, verb: "locks", lock: "\"NewYork\""),
        .detail(thread: 1, text: "waits for \"London\""),
        .detail(thread: 0, text: "waits for \"NewYork\""),
      ],
      first: [], threads: [[said("move(1)")], [said("move(2)")]], line: nil, key: "deadlock")
    #expect(
      shown.text == """
        thread 1                                thread 2
        1. move(1)
             locks "London"
             paused before it takes "NewYork"
                                                1. move(2)
                                                     locks "NewYork"
                                                     waits for "London"
             waits for "NewYork"
        """)
  }
}

/// Points a test gives, saying how each lock asked of it goes, and keeping what it was told.
final class Scripted: Points, @unchecked Sendable {
  var here = true
  var taken: Taken = .held
  var unlocks = true
  var told: [String] = []

  func point(_ at: String) { told.append(at) }
  func lock(_ lock: LockName) -> Taken {
    told.append("lock")
    return taken
  }
  func tryLock(_ lock: LockName) -> Taken {
    told.append("try")
    return taken
  }
  func unlock(_ lock: LockName) -> Bool {
    told.append("unlock")
    return unlocks
  }
}

@Suite struct MutexTests {
  @Test func offAScheduleItIsAPlainLock() {
    let count = ProptasticSync.Mutex(1)
    count.withLock { count in count += 1 }
    #expect(count.withLock { count in count } == 2)
    #expect(count.withLockIfAvailable { count in count } == 2)
    let account = lock("account")
    #expect(account.name.called == .given("account"))
    #expect(account.withLock { _ in 3 } == 3)
  }

  @Test func onAScheduleEachTakeIsTheSchedules() {
    let count = ProptasticSync.Mutex(1)
    let points = Scripted()
    Scheduling.$points.withValue(points) {
      #expect(count.withLock { count in count } == 1)
      points.taken = .over
      #expect(count.withLock { count in count } == 1)
      #expect(count.withLockIfAvailable { count in count } == 1)
      points.taken = .busy
      #expect(count.withLockIfAvailable { count in count } == nil)
      points.taken = .held
      #expect(count.withLockIfAvailable { count in count } == 1)
    }
    #expect(points.told == ["lock", "unlock", "lock", "unlock", "try", "try", "try", "unlock"])
  }

  @Test func whatTheBodyThrowsIsThrownOnAScheduleOrOff() {
    let count = ProptasticSync.Mutex(1)
    let points = Scripted()
    let throwing = { (taken: Taken?) in
      points.taken = taken ?? .held
      let thrown = { (body: () throws(Broke) -> Void) in
        _ = #expect(throws: Broke.self, performing: body)
      }
      let run = {
        thrown { () throws(Broke) in try count.withLock { _ throws(Broke) in throw Broke() } }
        thrown { () throws(Broke) in
          _ = try count.withLockIfAvailable { _ throws(Broke) in throw Broke() }
        }
      }
      if taken == nil { run() } else { Scheduling.$points.withValue(points, operation: run) }
    }
    throwing(nil)
    throwing(.held)
    throwing(.over)
    #expect(points.told == ["lock", "unlock", "try", "unlock", "lock", "unlock", "try"])
  }

  @Test func pointsForAnotherThreadAreNoneOfThisOnes() {
    let count = ProptasticSync.Mutex(1)
    let points = Scripted()
    points.here = false
    Scheduling.$points.withValue(points) { _ = count.withLock { count in count } }
    #expect(points.told.isEmpty)
    #expect(count.name.called == .made("Mutex", fileID: #fileID, line: #line - 5))
  }
}

@Suite struct EndedTests {
  /// A call of `thread`'s first step, started at 0, that went as `took`.
  func call(_ thread: Int, _ took: Took) -> Call {
    Call(thread: thread, number: 1, start: 0, end: 0, took: took)
  }

  @Test func aStepThatEndedGoesOnUnlessItFailedOrTheScheduleIsOver() {
    var control = Control(threads: 2, explorer: Explorer(bound: 0))
    _ = control.tick()
    let done = control.ended(call(0, .skipped))
    #expect(done && control.calls == [Call(thread: 0, number: 1, start: 0, end: 1, took: .skipped)])
    #expect(control.events == [.ended(thread: 0, text: "skipped")])
    let fault = Fault(message: "no", kind: .issue(at: nil))
    let failed = control.ended(call(1, .failed(fault)))
    #expect(!failed && control.ended == .failed(thread: 1, number: 1, fault: fault))
    let over = control.ended(call(0, .done))
    #expect(!over && control.calls.count == 1)
  }
}
