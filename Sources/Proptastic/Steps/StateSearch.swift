/// Every state a small stateful model reaches, for `.inEveryState(…)` (decision 223): from each
/// state's shortest run, every way to take one step more, breadth first, each run taken from the
/// start. A run that ends in a state not seen before is that state's shortest. States are told
/// apart by what the test's closure gives, so once they've all been visited, each further run that
/// reached a state goes one step on too: it must go on as the first did, or what the closure gives
/// leaves something out.
struct StateSearch {
  private let places: Places
  private let most: Int
  private var at: Stage? = .start(again: false)
  private var states = [State(first: Reaching(choices: [], steps: 0))]
  /// The other runs to compare, each state's first before any state's second, and how many were.
  private var others: [(place: Int, which: Int)] = []
  private var compared = 0
  private var runs = 0

  /// A search that makes at most `most` runs to visit the states, then as many to compare, up to
  /// 100,000: the other runs grow far faster than the states, so a search given more to visit
  /// would spend far longer comparing.
  init(_ places: Places, most: Int) {
    places.forget()
    self.places = places
    self.most = most
  }

  /// The most runs a search given `most` to visit the states makes, the comparing ones among them.
  /// It stops far past what could ever run, where what's reckoned from it still fits an `Int`.
  static func limit(_ most: Int) -> Int { min(most, .max / 1_000) + comparing(most) }

  private static func comparing(_ most: Int) -> Int { min(most, mostValues) }

  /// A run to a state: the choices up to where its steps end, and how many steps those are.
  private struct Reaching {
    var choices: [Choice]
    var steps: Int

    /// This run's choices, then one step more, `step`.
    func then(_ step: [Choice]) -> [Choice] { choices + [Choice(value: 1, bound: 1)] + step }
  }

  /// A way to take one step more: its choices, and the place it ends at, nil for a draw discarded.
  private struct Way {
    let step: [Choice]
    let to: Int?

    /// Whether another run's step, of the same values, went where this one did. Their bounds may
    /// differ: a bound that matters gives one run a way the other hasn't.
    func goes(as other: Way) -> Bool {
      to == other.to && step.map(\.value) == other.step.map(\.value)
    }
  }

  /// The `way`th way on from the state at `place`: a run to where it ends.
  private struct Via {
    let place: Int
    let way: Int
  }

  /// A state reached: the shortest run to it, each way on from there, and the other runs to it, by
  /// the way each came, as a search keeps many.
  private struct State {
    let first: Reaching
    var ways: [Way] = []
    var others: [Via] = []

    /// The shortest run to this state, then its `way`th way on.
    func on(_ way: Int) -> Reaching {
      Reaching(choices: first.then(ways[way].step), steps: first.steps + 1)
    }
  }

  /// One step more after the run `from` to the state at `place`: the next step's choices, and the
  /// ways taken before it.
  private struct Onward {
    let place: Int
    let from: Reaching
    var step: [Choice] = []
    var ways = 0

    /// The run one step longer, as `drawn`, and that step's choices. A run that `ended` read a
    /// last choice saying no step follows, but at the longest there is; one whose draw was
    /// discarded stopped at the step.
    func took(_ drawn: [Choice], ended: Bool) -> (run: Reaching, step: [Choice]) {
      let steps = from.steps + 1
      let choices = Array(drawn.dropLast(ended && steps < mostSteps ? 1 : 0))
      return (
        Reaching(choices: choices, steps: steps), Array(choices[(from.choices.count + 1)...])
      )
    }

    /// The next way on, `step`.
    func on(to step: [Choice]) -> Onward {
      Onward(place: place, from: from, step: step, ways: ways + 1)
    }
  }

  /// A run, and the step it's to be shown taking: nil where it can't take it.
  private struct Differing {
    let from: Reaching
    let step: [Choice]?

    /// The runs that show it: the run, then with the step.
    var runs: [[Choice]] { [from.choices] + (step.map { step in [from.then(step)] } ?? []) }
  }

  /// What a run shown again took, and the place it ended at.
  private struct Went {
    let taken: [String]
    let to: Int?
  }

  /// Two runs to the state at `place` that go on from it differently, run again to be shown: what's
  /// left to run, and what ran.
  private struct Unlike {
    let place: Int
    let one: Differing
    let another: Differing
    var left: [[Choice]]
    var shown: [Went] = []

    init(place: Int, _ one: Differing, _ another: Differing) {
      self.place = place
      self.one = one
      self.another = another
      left = one.runs + another.runs
    }
  }

  /// Where the search is.
  private enum Stage {
    /// No step taken: the state at the start, which a second run must reach again.
    case start(again: Bool)
    /// Each way on from a state's shortest run.
    case visiting(Onward)
    /// Each way on from another run to a state.
    case comparing(Onward)
    /// The two runs that went on differently, run again to be shown.
    case showing(Unlike)
  }

  /// Why it can't say it visited every state.
  struct Stopped: Error, Equatable {
    let header: String
    let facts: [Fact]
    let hint: String

    /// What the property `name` fails with, `width` wide.
    func message(_ name: String, width: Int) -> String {
      block("\(name) failed: \(header)", facts: facts, warnings: [hint], width: width)
    }
  }

  /// Whether there's nothing left to run.
  var done: Bool { at == nil }

  /// How many states it has visited.
  var visited: Int { states.count }

  /// The next run's choices; none once it's done, or for the run of no steps.
  var next: [Choice] {
    switch at {
    case .visiting(let onward), .comparing(let onward): onward.from.then(onward.step)
    case .showing(let unlike): unlike.left[0]
    case .start, nil: []
    }
  }

  /// The run of `drawn` didn't fail, and `ended`, or its draw was discarded: chooses the next.
  mutating func went(_ drawn: [Choice], ended: Bool) throws(Stopped) {
    runs += 1
    let place = places.place()
    let to = ended ? place : nil
    switch at {
    case .start(let again): try started(again: again, to)
    case .visiting(let onward): try visited(onward, drawn, to)
    case .comparing(let onward): alike(onward, drawn, to)
    case .showing(let unlike): try showed(unlike, to)
    case nil: return
    }
  }

  /// The run of no steps, taken twice: both must end in one state.
  private mutating func started(again: Bool, _ to: Int?) throws(Stopped) {
    if to == 1 {
      throw Stopped(
        header: "its state at the start isn't equal to itself",
        facts: [
          Fact(key: "one run", value: places.text(0)), Fact(key: "another", value: places.text(1)),
        ],
        hint: "a run of no steps must always end in one state: give .inEveryState { … } what the "
          + "next step depends on, and start each run the same")
    }
    guard again else {
      at = .start(again: true)
      return
    }
    try visit(0)
  }

  /// Goes on from the state at `place`, or, once there's none, to compare the other runs.
  private mutating func visit(_ place: Int) throws(Stopped) {
    guard place < states.count else {
      others = toCompare
      runs = 0
      return compare()
    }
    let first = states[place].first
    guard first.steps < mostSteps else {
      throw tooMany("the \(mostSteps) steps a run may take", more: "")
    }
    try enough()
    at = .visiting(Onward(place: place, from: first))
  }

  /// Refuses to go on once its runs are spent.
  private func enough() throws(Stopped) {
    if runs >= most {
      throw tooMany("\(grouped(most)) runs", more: "allow more with .limit(…), ")
    }
  }

  /// It ran out of `limit`; `more` says how to allow more of it, where that can be.
  private func tooMany(_ limit: String, more: String) -> Stopped {
    Stopped(
      header: "\(limit) didn't reach every state",
      facts: [
        Fact(key: "states so far", value: grouped(states.count)),
        Fact(key: "the furthest", value: "\(furthest) in"),
      ],
      hint: "bound what the steps draw or how far the state can go, leave out of "
        + ".inEveryState { … } what no step depends on, \(more)or take it off to sample runs")
  }

  /// One way on from a state's shortest run ended at `to`.
  private mutating func visited(_ onward: Onward, _ drawn: [Choice], _ to: Int?) throws(Stopped) {
    let (run, step) = onward.took(drawn, ended: to != nil)
    let via = Via(place: onward.place, way: states[onward.place].ways.count)
    states[onward.place].ways.append(Way(step: step, to: to))
    if to == states.count {
      states.append(State(first: run))
    } else if let to, run.steps < mostSteps {
      states[to].others.append(via)
    }
    guard let following = sequence(after: step) else { return try visit(onward.place + 1) }
    try enough()
    at = .visiting(onward.on(to: following))
  }

  /// Every state's first other run, then every state's second, and so on.
  var toCompare: [(place: Int, which: Int)] {
    let most = states.map(\.others.count).reduce(0, max)
    return (0..<most).flatMap { which in
      states.indices.filter { place in states[place].others.indices.contains(which) }
        .map { place in (place: place, which: which) }
    }
  }

  /// Goes on to the next of the other runs, if there is one and there are runs left.
  private mutating func compare() {
    guard compared < others.count, runs < Self.comparing(most) else {
      at = nil
      return
    }
    let (place, which) = others[compared]
    let via = states[place].others[which]
    at = .comparing(Onward(place: place, from: states[via.place].on(via.way)))
  }

  /// One way on from another run to a state ended at `to`: it must be the way the first run to
  /// that state went, and the last where that was.
  private mutating func alike(_ onward: Onward, _ drawn: [Choice], _ to: Int?) {
    let (_, step) = onward.took(drawn, ended: to != nil)
    let state = states[onward.place]
    let way = Way(step: step, to: to)
    let first = state.ways[onward.ways]
    let following = sequence(after: step)
    let after = state.ways.dropFirst(onward.ways + 1).first?.step
    guard first.goes(as: way) else {
      return differ(onward, state.first, first.step, step)
    }
    guard (after == nil) == (following == nil) else {
      return differ(onward, state.first, after, following)
    }
    if let following {
      at = .comparing(onward.on(to: following))
    } else {
      compared += 1
      compare()
    }
  }

  /// Runs `first` and `onward`'s run again to be shown, each with the step they differ at.
  private mutating func differ(
    _ onward: Onward, _ first: Reaching, _ one: [Choice]?, _ another: [Choice]?
  ) {
    at = .showing(
      Unlike(
        place: onward.place, Differing(from: first, step: one),
        Differing(from: onward.from, step: another)))
  }

  /// One of the runs that show how two went on differently ended at `to`.
  private mutating func showed(_ shown: Unlike, _ to: Int?) throws(Stopped) {
    var unlike = shown
    unlike.left.removeFirst()
    unlike.shown.append(Went(taken: places.steps, to: to))
    at = .showing(unlike)
    guard unlike.left.isEmpty else { return }
    let split = unlike.one.runs.count
    throw Stopped(
      header: "two runs reach one state, then go on differently",
      facts: [
        Fact(key: "state", value: places.text(unlike.place)),
        Fact(key: "one run", value: wentOn(unlike.shown[..<split])),
        Fact(key: "another", value: wentOn(unlike.shown[split...])),
      ],
      hint: "the next step depends on something .inEveryState { … } leaves out: add it")
  }

  /// A run's steps, then how one step more went, `runs` the run and then with that step, if it
  /// could take it: `put(1), then take() → 0`.
  private func wentOn(_ runs: ArraySlice<Went>) -> String {
    let before = runs[runs.startIndex].taken
    let steps = before.isEmpty ? "no steps" : before.joined(separator: ", ")
    return "\(steps), then \(how(before, runs.dropFirst().first))"
  }

  private func how(_ before: [String], _ after: Went?) -> String {
    guard let after else { return "has no such step to take" }
    guard let to = after.to else { return "a step whose draw is discarded" }
    guard let step = after.taken.dropFirst(before.count).first else { return "skips that step" }
    return "\(step) → \(places.text(to))"
  }

  /// How many steps the furthest state is from the start: `7 steps`.
  private var furthest: String {
    counted(states[states.count - 1].first.steps, "step", "steps")
  }

  /// `theDeskKeepsItsLimit() passed in every state: 90, the furthest 7 steps in`, and, where the
  /// runs for it ran out, how many of the other runs to a state were compared.
  func passed(_ property: String) -> String {
    let cut =
      compared < others.count
      ? " · \(grouped(compared)) of \(grouped(others.count)) other runs to them compared" : ""
    return "\(property) passed in every state: \(grouped(states.count)), the furthest "
      + "\(furthest) in\(cut)"
  }
}
