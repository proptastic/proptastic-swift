import Foundation
import Testing

@testable import Proptastic

@Suite struct TurnsTests {
  @Test func aTaskWaitsForATurnUntilOneIsGivenBackTheLongestWaitingFirst() async {
    let turns = Turns(1)
    await turns.take()
    let order = TurnOrder()
    let first = Task {
      await turns.take()
      order.add(1)
    }
    while turns.waiters < 1 { await Task.yield() }
    let second = Task {
      await turns.take()
      order.add(2)
    }
    while turns.waiters < 2 { await Task.yield() }
    turns.give()
    await first.value
    #expect(order.seen == [1] && turns.waiters == 1)
    turns.give()
    await second.value
    turns.give()
    await turns.take()
    #expect(order.seen == [1, 2] && turns.waiters == 0)
    // The one turn is taken again: the next to ask waits.
    let third = Task { await turns.take() }
    while turns.waiters < 1 { await Task.yield() }
    turns.give()
    await third.value
  }
}

/// What tasks did, in the order they did it.
final class TurnOrder: @unchecked Sendable {
  private let lock = NSLock()
  private var done: [Int] = []

  func add(_ step: Int) { lock.withLock { done.append(step) } }
  var seen: [Int] { lock.withLock { done } }
}
