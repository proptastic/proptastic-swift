/// Runs `body` on a thread of proptastic's own, the calling task suspended, not blocked, until it
/// ends. A check blocks the thread it's on: a try's own code may wait, as a model's process and a
/// crash's replay in a child process do, and a stateful check waits while its threads run
/// elsewhere. A thread of Swift's cooperative pool mustn't block, as the pool is only as wide as the
/// machine has cores and a sleeping task needs one of its threads to wake: several checks at once,
/// each holding one, would leave other tasks, and a step that sleeps, no thread to go on with.
func onAHand<T>(_ body: () async -> T) async -> T {
  let hands = Hands.shared.hands(1)
  defer { Hands.shared.kept(hands, stuck: nil) }
  return await withTaskExecutorPreference(hands[0]) { await body() }
}
