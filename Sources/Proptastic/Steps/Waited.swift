import Foundation

/// `awaited` taken where a step must return: on a task on a thread of proptastic's own from
/// `pool`, which the task's structured children and the default actors it calls run on too, while
/// the calling thread waits for it to end (S13). So a run of steps, one at a time, takes a step
/// that awaits as it takes one that returns.
func waited<S>(_ awaited: @escaping (inout S) async throws -> Void, pool: Hands = .shared)
  -> (inout S) throws -> Void
{
  { state in
    let held = Held(state, awaited)
    let hands = pool.hands(1)
    hands[0].awaiting { await held.take() }
    held.done.wait()
    pool.kept(hands, left: [])
    state = held.state
    if let thrown = held.thrown { throw thrown }
  }
}

/// A step that awaits, and the state it's taken on, handed to the task that takes it: only that
/// task touches them until it's done, and the waiting thread only after.
private final class Held<S>: @unchecked Sendable {
  var state: S
  let awaited: (inout S) async throws -> Void
  var thrown: (any Error)?
  let done = DispatchSemaphore(value: 0)

  init(_ state: S, _ awaited: @escaping (inout S) async throws -> Void) {
    self.state = state
    self.awaited = awaited
  }

  /// Takes the step, keeping what it threw, then says it's done.
  func take() async {
    do { try await awaited(&state) } catch { thrown = error }
    done.signal()
  }
}
