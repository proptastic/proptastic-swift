/// Runs `body` on a thread of proptastic's own, the calling task suspended, not blocked, until it
/// ends. A stateful check blocks the thread it's on while its threads, or a step that awaits, run
/// elsewhere; and a thread of Swift's cooperative pool mustn't block, as the pool is only as wide as
/// the machine has cores, and a sleeping task needs one of its threads to wake: several checks at
/// once, each holding one, would leave a step that sleeps no thread to come back on.
func onAHand<T>(_ body: () async -> T) async -> T {
  let hands = Hands.shared.hands(1)
  defer { Hands.shared.kept(hands, left: []) }
  return await withTaskExecutorPreference(hands[0]) { await body() }
}
