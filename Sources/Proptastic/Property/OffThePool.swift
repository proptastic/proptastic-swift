import Foundation

/// Runs `body` on a thread of proptastic's own, the calling task suspended, not blocked, until it
/// ends. A check blocks the thread it's on: a try's own code may wait, as a model's process and a
/// crash's replay in a child process do, and a stateful check waits while its threads run
/// elsewhere. A thread of Swift's cooperative pool mustn't block, as the pool is only as wide as the
/// machine has cores and a sleeping task needs one of its threads to wake: several checks at once,
/// each holding one, would leave other tasks, and a step that sleeps, no thread to go on with.
/// At most as many run at once as `checking` lets, the rest waiting, suspended, for their turn: a
/// thread each, with no pool's width to bound them, a test run's every check would start at once.
func onAHand<T>(_ body: () async -> T) async -> T {
  await checking.take()
  defer { checking.give() }
  let hands = Hands.shared.hands(1)
  defer { Hands.shared.kept(hands, left: []) }
  return await withTaskExecutorPreference(hands[0]) { await body() }
}

/// How many checks run on threads of proptastic's own at once: as many as the machine has cores,
/// as Swift's cooperative pool let run before, and at least 4.
let checking = Turns(max(4, ProcessInfo.processInfo.activeProcessorCount))

/// Turns a bounded number of tasks take at once, the rest suspended until one is given back.
final class Turns: @unchecked Sendable {
  private let lock = NSLock()
  private var free: Int
  private var waiting: [CheckedContinuation<Void, Never>] = []

  /// `count` turns, all free.
  init(_ count: Int) {
    free = count
  }

  /// How many tasks wait for a turn.
  var waiters: Int { lock.withLock { waiting.count } }

  /// Takes a turn, waiting, suspended, while none is free.
  func take() async {
    await withCheckedContinuation { (turn: CheckedContinuation<Void, Never>) in
      lock.withLock {
        guard free == 0 else {
          free -= 1
          return turn.resume()
        }
        waiting.append(turn)
      }
    }
  }

  /// Gives a turn back: to the task that waited longest, if one does.
  func give() {
    lock.withLock {
      guard waiting.isEmpty else { return waiting.removeFirst().resume() }
      free += 1
    }
  }
}
