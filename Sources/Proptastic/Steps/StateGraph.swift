import Foundation

/// What a search over every state has found: each state, by its place, the order it was first told
/// in, and where each way on from it leads.
///
/// A search of millions of ways keeps four bytes for each. States mostly go on alike, so their
/// ways' choices are kept once, as a tree: each step drawn stands after the one that raised to it,
/// and a state keeps the last step taken from it, which says all those before.
final class StateGraph {
  /// A way on from a state: the state, and which of its ways.
  struct Way: Equatable {
    let state: Int
    let way: Int
  }

  /// How a run that was followed went: whether it reached the state it was sent to, and how many
  /// ways it took.
  struct Walked: Equatable {
    let arrived: Bool
    let ways: Int
  }

  /// Set on where a way leads when the run that took it went on from there.
  private static let wentOn: UInt32 = 1 << 31
  /// Where a way whose draw was discarded leads.
  private static let nowhere = wentOn - 1
  /// How long a run may go on for, in seconds, so none is much longer than a run from the start.
  private static let long = 1.0

  /// A state's ways on.
  private struct Ways {
    /// Where each way taken so far leads, in the order `.exhaustively()` runs a draw's values.
    var to: [UInt32] = []
    /// The step the last way took, by its place in the tree; 0 before any.
    var last = 0
    /// Whether a run that went on failed on the next way, left for a run straight to it.
    var left = false
    /// Where the state is in the order the search goes on from them, -1 for not yet in it.
    var placed = -1
  }

  /// A step in the tree: its choices, the step before it that raised to it, and the first step
  /// found after it, 0 for none.
  private struct Step {
    let choices: [Choice]
    let before: Int
    var after = 0
  }

  /// A step after another.
  struct Fork: Hashable {
    let before: Int
    let choices: [Choice]
  }

  /// The run being made: where it is, once it's reached the state it was sent to.
  private struct Walk {
    let sent: Int
    let lead: Int
    /// Whether it may go on past the way it was sent to take.
    var goesOn: Bool
    let began: Double
    var steps = 0
    /// The state it's at: nil before it's reached the one it was sent to, or where it didn't.
    var at: Int?
    /// The state the last way it took is from.
    var from: Int?
    /// How many choices its steps so far drew.
    var drew = 0
    var ways = 0

    var walked: Walked { Walked(arrived: at != nil, ways: ways) }
  }

  private let most: Int
  /// The time in seconds, as it goes.
  private let now: () -> Double
  private var states = [Ways(placed: 0)]
  private var steps = [Step(choices: [], before: 0)]
  /// The steps after a step but the first found, few where states go on alike.
  private(set) var forks: [Fork: Int] = [:]
  /// The runs made to visit, each way a run took counted as one.
  private(set) var runs = 0
  private var walk: Walk?

  /// Nothing found but the state at the start, which `most` runs may go on from.
  init(most: Int, now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
    self.most = most
    self.now = now
  }

  /// Whether as many runs were made as there may be.
  var spent: Bool { runs >= most }

  /// Counts a run that took no way.
  func ran() { runs += 1 }

  /// How many ways were taken from `state`.
  func ways(_ state: Int) -> Int { states[state].to.count }

  /// Where `state` is in the order the search goes on from them, or -1.
  func placed(_ state: Int) -> Int { states[state].placed }

  func place(_ state: Int, _ placed: Int) { states[state].placed = placed }

  /// Whether `way` was taken.
  func taken(_ way: Way) -> Bool { way.way < ways(way.state) }

  /// Where `way`, which was taken, leads: nil where its draw was discarded.
  func leads(_ way: Way) -> Int? {
    let to = states[way.state].to[way.way] & ~Self.wentOn
    return to == Self.nowhere ? nil : Int(to)
  }

  /// The step each way taken from `state` took, in order.
  func steps(_ state: Int) -> [Int] {
    var step = states[state].last
    let last = (0..<ways(state)).map { _ in
      defer { step = steps[step].before }
      return step
    }
    return last.reversed()
  }

  /// The step `way`, which was taken, took.
  func step(_ way: Way) -> Int {
    (way.way + 1..<ways(way.state)).reduce(states[way.state].last) { step, _ in steps[step].before }
  }

  /// The choices the step `step` drew.
  func choices(_ step: Int) -> [Choice] { steps[step].choices }

  /// The choices to ask `state`'s next way for, its last way's as an odometer turns: nil once every
  /// way was taken.
  func asks(_ state: Int) -> [Choice]? {
    let ways = states[state]
    return ways.to.isEmpty ? [] : sequence(after: steps[ways.last].choices)
  }

  /// The next way on from `state`, drawn as `step`, leads to `to`, nil where its draw was
  /// discarded.
  func took(_ state: Int, _ step: [Choice], to: Int?) {
    runs += 1
    while let to, to >= states.count { states.append(Ways()) }
    states[state].last = after(states[state].last, step)
    states[state].to.append(to.map(UInt32.init) ?? Self.nowhere)
    states[state].left = false
  }

  /// The step drawn as `choices` after the step `before`, added to the tree if it's new. One that
  /// draws nothing is the tree's root, which has no choices either.
  private func after(_ before: Int, _ choices: [Choice]) -> Int {
    let first = steps[before].after
    if steps[first].choices == choices { return first }
    if first == 0 {
      steps[before].after = steps.count
    } else {
      let fork = Fork(before: before, choices: choices)
      if let found = forks[fork] { return found }
      forks[fork] = steps.count
    }
    steps.append(Step(choices: choices, before: before))
    return steps.count - 1
  }
}

extension StateGraph {
  /// The next run is sent to `state`, `lead` steps in, and `goesOn` past the way it takes from
  /// there, or stops where it says.
  func follow(_ state: Int, lead: Int, goesOn: Bool) {
    walk = Walk(
      sent: state, lead: lead, goesOn: goesOn, began: now(), at: lead == 0 ? state : nil)
  }

  /// The run drew one step more, the last of its choices `drawn` from `from` on, past the flag that
  /// says it follows, and is at the state `place` gives, told whether the run could end there: the
  /// choices to ask for its next step, where it goes on. Not once it `marked` a label, as it's then
  /// a run to count by itself.
  func stepped(
    _ drawn: [Choice], from: Int, marked: () -> Bool, place: (_ ends: Bool) -> Int
  ) -> [Choice]? {
    guard var walk else { return nil }
    defer { self.walk = walk }
    walk.steps += 1
    walk.drew = drawn.count
    if walk.steps == walk.lead { walk.at = place(false) == walk.sent ? walk.sent : nil }
    guard walk.steps > walk.lead, walk.goesOn, let before = walk.at else { return nil }
    let to = place(true)
    (walk.from, walk.at) = (before, to)
    walk.ways += 1
    took(before, Array(drawn[from...]), to: to)
    let asks = marked() || stops(walk) || states[to].left ? nil : asks(to)
    walk.goesOn = asks != nil
    if walk.goesOn { states[before].to[ways(before) - 1] |= Self.wentOn }
    return asks
  }

  private func stops(_ walk: Walk) -> Bool {
    walk.steps == mostSteps || spent || now() - walk.began > Self.long
  }

  /// The run that was followed ended, or, `discarded`, all it had drawn, its last draw was: how it
  /// went, nil where none was followed.
  func ended(discarded: [Choice]?) -> Walked? {
    guard var walk else { return nil }
    self.walk = nil
    if let discarded, walk.goesOn, let at = walk.at {
      took(at, Array(discarded.dropFirst(walk.drew + 1)), to: nil)
      walk.ways += 1
    }
    return walk.walked
  }

  /// The run that was followed, if one was, failed: how many ways it took first. Where it took one,
  /// the one it failed on is left for a run straight to it, which takes the fewest steps.
  func failed() -> Int {
    defer { walk = nil }
    guard let walk, let at = walk.at, let from = walk.from else { return 0 }
    states[at].left = true
    states[from].to[ways(from) - 1] &= ~Self.wentOn
    return walk.ways
  }

  /// The ways the run that took `way` took before it, from the state it was sent to: `order` says
  /// which states runs were sent to, in turn.
  func before(_ way: Way, order: some Sequence<Int>) -> (sent: Int, ways: [Way]) {
    var taken = Array(repeating: 0, count: states.count)
    for sent in order {
      while taken[sent] < ways(sent) {
        let (run, found) = again(sent, &taken, before: way)
        if found { return (sent, run) }
      }
    }
    return (way.state, [])
  }

  /// The ways of the next run sent to `state`, each state's first `taken` having been taken before
  /// it: all of them, or those before `way` once it's `found`.
  private func again(_ state: Int, _ taken: inout [Int], before way: Way) -> (
    run: [Way], found: Bool
  ) {
    var (next, run) = (Way(state: state, way: taken[state]), [Way]())
    while next != way {
      taken[next.state] += 1
      run.append(next)
      let to = states[next.state].to[next.way]
      if to & Self.wentOn == 0 { return (run, false) }
      let at = Int(to & ~Self.wentOn)
      next = Way(state: at, way: taken[at])
    }
    return (run, true)
  }
}
