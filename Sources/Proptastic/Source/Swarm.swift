/// Which steps a run picks from: in three runs of four, all of them; in the fourth, each kept
/// or left out as a coin falls, so some runs are all deposits and fill what an even mix never does.
/// It only leans where a random draw lands, and the choice is recorded the same either way, so
/// replays, shrinking and saved choices are as they'd be without it.
struct Swarm {
  /// Whether the run being drawn leaves any out.
  fileprivate var on = false
  /// The steps the run keeps, by name, once its first is picked.
  fileprivate var named: [Bool]?
  /// The cases the run keeps of steps given as values, once its first is picked.
  fileprivate var cases: [Bool]?
  /// Whether the next pick among several cases is a step's.
  fileprivate var nextIsStep = false
}

extension Source {
  /// Starts a run of steps: at random, one in four leaves some out.
  func startSwarm() {
    swarm = Swarm(on: lean(0.25, 1) != nil)
  }

  /// Which of `count` steps comes next, each the run keeps as likely.
  func step(of count: Int) -> Int {
    let bound = UInt64(count - 1)
    if swarm.on {
      let kept = swarm.named ?? keeping(count)
      swarm.named = kept
      if let place = among(kept, { _ in 1 }) {
        return Int(record(place, bound))
      }
    }
    return Int(even(bound))
  }

  /// What `draw` draws, a step of which there are `cases`: the first pick among several cases it
  /// makes is of those the run keeps.
  func drawingStep<T>(cases: Int, _ draw: () -> T) -> T {
    swarm.nextIsStep = swarm.on && cases > 1
    defer { swarm.nextIsStep = false }
    return draw()
  }

  /// A pick among `count` cases, each weighing what `weight` says, up to their total weight: by
  /// their weights, and, for a step, among those the run keeps.
  func pick(among count: Int, _ weight: (Int) -> UInt64) -> UInt64 {
    let bound = (0..<count).reduce(0) { total, at in total + weight(at) } - 1
    if swarm.nextIsStep, count > 1 {
      swarm.nextIsStep = false
      let kept = swarm.cases ?? keeping(count)
      swarm.cases = kept
      // Where the cases to pick from differ between steps, the run keeps the first's.
      if kept.count == count, let place = among(kept, weight) {
        return record(place, bound)
      }
    }
    return even(bound)
  }

  /// Which of `count` a run keeps: each as a coin falls, and at least one.
  private func keeping(_ count: Int) -> [Bool] {
    var kept = (0..<count).map { _ in lean(0.5, 1) != nil }
    if !kept.contains(true), let one = lean(1, count) {
      kept[one] = true
    }
    return kept
  }

  /// A pick by weight among those `kept`, as its place among them all; nil where nothing is drawn
  /// at random, as in a replay, or they weigh more than an `Int32` counts.
  private func among(_ kept: [Bool], _ weight: (Int) -> UInt64) -> UInt64? {
    let total = kept.indices.reduce(0) { total, at in total + (kept[at] ? weight(at) : 0) }
    guard total <= UInt64(Int32.max), let leaned = lean(1, Int(total)) else { return nil }
    var left = UInt64(leaned)
    var place: UInt64 = 0
    var at = 0
    while !kept[at] || left >= weight(at) {
      if kept[at] { left -= weight(at) }
      place += weight(at)
      at += 1
    }
    return place + left
  }
}
