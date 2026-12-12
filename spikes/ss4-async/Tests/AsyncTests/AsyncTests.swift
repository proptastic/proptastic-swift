import Foundation
import Spike
import Testing

/// A counter two async steps increment, with a suspension between the read and the write.
final class Counter: @unchecked Sendable {
  var value = 0
  func increment() async {
    let read = value
    await Task.yield()
    value = read + 1
  }
}

/// An actor whose withdraw checks the balance, suspends, then takes the money: reentrancy lets
/// two withdrawals both pass the check.
actor Bank {
  var balance = 100
  func withdraw(_ amount: Int) async {
    guard balance >= amount else { return }
    await audit()
    balance -= amount
  }
  nonisolated func audit() async { await Task.yield() }
  func read() -> Int { balance }
}

/// Every schedule of up to `depth` choices, each choice 0 or 1.
func schedules(depth: Int) -> [[Int]] {
  (0..<(1 << depth)).map { bits in (0..<depth).map { (bits >> $0) & 1 } }
}

@Test func lostUpdate() async {
  var seen: [Int: [Int]] = [:]
  var points = Set<Int>()
  var stalls = 0
  for choices in schedules(depth: 6) {
    let counter = Counter()
    let (value, count, stalled) = await runSteps(
      [{ await counter.increment() }, { await counter.increment() }], choices: choices,
      result: { counter.value })
    if seen[value] == nil { seen[value] = choices }
    points.insert(count)
    if stalled { stalls += 1 }
  }
  print("SS4 lostUpdate outcomes=\(seen.keys.sorted()) first schedule for each=\(seen) points=\(points.sorted()) stalls=\(stalls)")
  // The same choices again give the same outcome.
  if let losing = seen[1] {
    var again: [Int] = []
    for _ in 0..<20 {
      let counter = Counter()
      again.append(await runSteps(
        [{ await counter.increment() }, { await counter.increment() }], choices: losing,
        result: { counter.value }).0)
    }
    print("SS4 lostUpdate replay of \(losing) x20: \(Set(again))")
  }
}

@Test func actorReentrancy() async {
  var seen: [Int: [Int]] = [:]
  var stalls = 0
  for choices in schedules(depth: 8) {
    let bank = Bank()
    let (balance, _, stalled) = await runSteps(
      [{ await bank.withdraw(60) }, { await bank.withdraw(60) }], choices: choices,
      result: { () -> Int in
        let box = Box()
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached { box.value = await bank.read(); semaphore.signal() }
        semaphore.wait()
        return box.value
      })
    if seen[balance] == nil { seen[balance] = choices }
    if stalled { stalls += 1 }
  }
  print("SS4 actorReentrancy balances=\(seen.keys.sorted()) first schedule for each=\(seen) stalls=\(stalls)")
}

final class Box: @unchecked Sendable { var value = 0 }

/// A step that sleeps: its wakeup comes from a timer outside the executor.
@Test func sleepLeavesTheExecutor() async {
  let counter = Counter()
  let (value, points, stalled) = await runSteps(
    [{ try? await Task.sleep(nanoseconds: 1_000_000); await counter.increment() }], choices: [],
    result: { counter.value })
  print("SS4 sleep value=\(value) points=\(points) stalled=\(stalled)")
}

/// A step that hands work to a detached task, which doesn't inherit the executor preference.
@Test func detachedLeavesTheExecutor() async {
  let counter = Counter()
  let (value, points, stalled) = await runSteps(
    [{ await Task.detached { await counter.increment() }.value }], choices: [],
    result: { counter.value })
  print("SS4 detached value=\(value) points=\(points) stalled=\(stalled)")
}

/// Where child and unstructured tasks run: on the executor (counted by `Controlled`) or off it.
@Test func whatInherits() async {
  final class Where: @unchecked Sendable { var lines: [String] = []; let lock = NSLock() }
  let found = Where()
  @Sendable func note(_ label: String) {
    let onDriver = onTheExecutor()
    found.lock.withLock { found.lines.append("\(label)=\(onDriver ? "executor" : "off")") }
  }
  _ = await runSteps(
    [{
      note("step")
      async let child: Void = note("async let")
      await child
      await withTaskGroup(of: Void.self) { group in group.addTask { note("task group") } }
      await Task { note("Task {}") }.value
      await Task.detached { note("Task.detached") }.value
      await MainActor.run { note("MainActor") }
    }], choices: [], result: { 0 })
  print("SS4 inherits", found.lines.joined(separator: " "))
}
