/// Every state a small stateful model reaches, for `.inEveryState(…)` (decision 223): from each
/// state's shortest run, every way to take one step more, breadth first, each run taken from the
/// start. A run that ends in a state not seen before is that state's shortest. States are told
/// apart by what the test's closure gives, so once they've all been visited, each further run that
/// reached a state goes one step on too: it must go on as the first did, or what the closure gives
/// leaves something out.
///
/// Past 100,000 runs, a run walks on: having taken the way it was sent to take, it takes the next
/// one not yet taken from wherever that led, and so on, so a way costs about a step, not a run from
/// the start (decision 225). What's visited, in which order, is the same: a state's shortest run is
/// still the first way to it, breadth first, and a failure on a walk is left for the shortest run
/// to meet.
struct StateSearch {
  typealias Way = StateGraph.Way

  private let places: Places
  private let most: Int
  /// After how many runs they walk on, and whether one has, as each run is followed from then on.
  private let walksAfter: Int
  private var walked = false
  private var at: Stage? = .start(again: false)
  /// The states in the order the fewest steps reach them.
  private var order = [First(state: 0, before: 0, way: 0, step: 0, steps: 0)]
  /// The shortest run to the state being gone on from.
  private var from = Reaching(choices: [], steps: 0)
  /// The first run that failed on a walk past the way it was sent to take, which the shortest run
  /// to it may not fail on.
  private var broke: (choices: [Choice], fault: Fault)?
  /// The other runs to compare, each state's first before any state's second; how many there are,
  /// those there will never be runs to compare among them; how many were, and in how many runs.
  private(set) var others: [(to: Int, by: Way)] = []
  private var everyOther = 0
  private var compared = 0
  private var runs = 0

  /// A search that makes at most `most` runs to visit the states, then as many to compare, up to
  /// 100,000: the other runs grow far faster than the states, so a search given more to visit
  /// would spend far longer comparing.
  init(_ places: Places, most: Int, walksAfter: Int) {
    places.forget(most: most)
    self.places = places
    self.most = most
    self.walksAfter = walksAfter
  }

  private var graph: StateGraph { places.graph }

  /// The most runs a search given `most` to visit the states makes, the comparing ones among them.
  /// It stops far past what could ever run, where what's reckoned from it still fits an `Int`.
  static func limit(_ most: Int) -> Int { min(most, .max / 1_000) + comparing(most) }

  private static func comparing(_ most: Int) -> Int { min(most, mostValues) }

  /// Where the search is.
  private indirect enum Stage {
    /// No step taken: the state at the start, which a second run must reach again.
    case start(again: Bool)
    /// Each way on from the shortest run to the state at this place in the order, the next the
    /// one these choices ask for.
    case visiting(Int, asks: [Choice])
    /// Each way on from another run to a state.
    case comparing(Onward)
    /// The ways there of a run that strayed, then, where each leads where it did, what it was for.
    case retracing(Retracing, then: Stage)
    /// The two runs that went on differently, run again to be shown.
    case showing(Unlike)
    /// The run a walk failed on, which no shorter run did, again: how the property ends.
    case breaking([Choice], Fault)
  }

  /// Whether there's nothing left to run.
  var done: Bool { at == nil }

  /// How many states it has visited.
  var visited: Int { order.count }

  /// The next run's choices; none once it's done, or for the run of no steps.
  var next: [Choice] {
    switch at {
    case .visiting(_, let asks): from.then(asks)
    case .comparing(let onward): onward.from.then(onward.step)
    case .retracing(let retracing, _): along(Array(retracing.path.prefix(retracing.ways))).choices
    case .showing(let unlike): unlike.left[0]
    case .breaking(let choices, _): choices
    case .start, nil: []
    }
  }

  /// Follows the next run where it needs to be: once it may walk on, `may` saying nothing else
  /// needs each run to take one way, and from then on, as a state's shortest run is then put
  /// together from others' steps. Whether it's followed.
  mutating func follows(_ may: Bool) -> Bool {
    let walks = may && graph.runs >= walksAfter
    switch at {
    case .visiting(let place, _) where walks || walked:
      graph.follow(order[place].state, lead: from.steps, goesOn: walks)
    case .comparing(let onward) where walked:
      graph.follow(onward.state, lead: onward.from.steps, goesOn: false)
    default: return false
    }
    walked = true
    return true
  }

  /// The run of `drawn` didn't fail, and `ended`, or its draw was discarded: chooses the next. How
  /// many ways past its first it took, each a run of its own to count.
  @discardableResult
  mutating func went(_ drawn: [Choice], ended: Bool) throws(Stopped) -> Int {
    let place = places.place()
    let to = ended ? place : nil
    let walked = graph.ended(discarded: ended ? nil : drawn)
    if let walked, let at, !walked.arrived {
      strayed(at)
      return 0
    }
    switch at {
    case .start(let again): try started(again: again, to)
    case .visiting(let place, _):
      let ways = walked?.ways ?? 0
      if ways == 0 { graph.took(order[place].state, from.took(drawn, ended: ended), to: to) }
      try goOn(place)
      return max(ways - 1, 0)
    case .comparing(let onward): alike(onward, onward.from.took(drawn, ended: ended), to)
    case .retracing(let retracing, let then): try retraced(retracing, then: then, to)
    case .showing(let unlike): try showed(unlike, drawn, to)
    case .breaking, nil: break
    }
    return 0
  }

  /// The run of `drawn` failed with `fault`: how many ways it took first, where it was past the way
  /// it was sent to take, so the failure is left for a shorter run to meet; 0 where it's how the
  /// property ends.
  mutating func failed(_ drawn: [Choice], _ fault: Fault) -> Int {
    let ways = graph.failed()
    if case .visiting(let place, _) = at {
      broke = broke ?? (drawn, fault)
      // With a run that broke, it ends on that run, not stopped.
      _ = stopped(from: place)
    }
    return ways
  }

  /// What the run a walk failed on, made again, fails with though it passes now, as it did fail:
  /// nil where the run just made isn't that one.
  var broken: Fault? {
    guard case .breaking(_, let fault) = at else { return nil }
    return fault
  }

  /// Ends the search before it's done, its budget spent: whether a walk failed, so that run is
  /// still to be made again.
  mutating func breaks() -> Bool {
    guard let broke else { return false }
    at = .breaking(broke.choices, broke.fault)
    return true
  }

  /// The run of no steps, taken twice: both must end in one state.
  private mutating func started(again: Bool, _ to: Int?) throws(Stopped) {
    graph.ran()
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
    try goOn(0)
  }

  /// Goes on from the state at `place` in the order while it has ways left to take, then from the
  /// next that has, or, once there's none, to compare the other runs.
  private mutating func goOn(_ place: Int) throws(Stopped) {
    if let stopped = stopped(from: place) { throw stopped }
  }

  /// Goes on as `goOn` does: why it can't, where it ran out of a limit.
  private mutating func stopped(from place: Int) -> Stopped? {
    var (next, asks) = (place, graph.asks(order[place].state))
    while asks == nil {
      placeFrom(next)
      next += 1
      guard next < order.count else {
        visitedAll()
        return nil
      }
      guard order[next].steps < mostSteps else {
        return tooMany(from: next, "the \(mostSteps) steps a run may take", more: "")
      }
      from = along(path(next))
      asks = graph.asks(order[next].state)
    }
    guard !graph.spent else {
      return tooMany(
        from: next, "\(grouped(most)) runs", more: "allow more with .limit(…), ")
    }
    at = asks.map { asks in .visiting(next, asks: asks) }
    return nil
  }

  /// Compares the other runs, every state visited, unless a walk failed, as that's how it ends.
  private mutating func visitedAll() {
    guard !breaks() else { return }
    findOthers()
    compare()
  }

  /// Puts each state first reached from the state at `place` next in the order.
  private mutating func placeFrom(_ place: Int) {
    let (state, steps) = (order[place].state, order[place].steps + 1)
    var taken: [Int]?
    for way in 0..<graph.ways(state) {
      guard let to = graph.leads(Way(state: state, way: way)), graph.placed(to) < 0
      else { continue }
      let known = taken ?? graph.steps(state)
      taken = known
      graph.place(to, order.count)
      order.append(First(state: to, before: place, way: way, step: known[way], steps: steps))
    }
  }

  /// The ways the shortest run to the state at `place` takes.
  private func path(_ place: Int) -> [Leg] {
    var (path, at) = ([Leg](), place)
    while at != 0 {
      let first = order[at]
      path.append(Leg(way: Way(state: order[first.before].state, way: first.way), step: first.step))
      at = first.before
    }
    return path.reversed()
  }

  /// The shortest run's ways to `state`.
  private func path(to state: Int) -> [Leg] { path(graph.placed(state)) }

  /// The run that takes the ways of `path`.
  private func along(_ path: [Leg]) -> Reaching {
    var choices: [Choice] = []
    for leg in path {
      choices.append(Choice(value: 1, bound: 1))
      choices += graph.choices(leg.step)
    }
    return Reaching(choices: choices, steps: path.count)
  }

  private func leg(_ way: Way) -> Leg { Leg(way: way, step: graph.step(way)) }

  /// It ran out of `limit` going on from the state at `place`, unless a walk failed, as that's how
  /// it ends then: what it found, each state as few steps in as the ways taken so far reach it.
  /// `more` says how to allow more of it, where that can be.
  private mutating func tooMany(from place: Int, _ limit: String, more: String) -> Stopped? {
    guard !breaks() else { return nil }
    var next = place
    while next < order.count {
      placeFrom(next)
      next += 1
    }
    return Stopped(
      header: "\(limit) didn't reach every state",
      facts: [
        Fact(key: "states so far", value: grouped(order.count)),
        Fact(key: "the furthest", value: "\(furthest) in"),
      ],
      hint: "bound what the steps draw or how far the state can go, leave out of "
        + ".inEveryState { … } what no step depends on, \(more)or take it off to sample runs")
  }
}

extension StateSearch {
  /// Finds the other runs to a state: each state's first, then each state's second, and so on, as
  /// many as there could be runs for.
  private mutating func findOthers() {
    var counts = Array(repeating: 0, count: order.count)
    eachOther { to, _ in counts[to] += 1 }
    everyOther = counts.reduce(0, +)
    // The fewest from each state that make as many as there are runs for.
    let most = min(Self.comparing(self.most), everyOther)
    var (enough, rounds) = (0, 0)
    while enough < most {
      enough += counts.count { count in count > rounds }
      rounds += 1
    }
    var found: [[Int: Way]] = Array(repeating: [:], count: rounds)
    var seen = Array(repeating: 0, count: order.count)
    eachOther { to, by in
      if seen[to] < rounds { found[seen[to]][to] = by }
      seen[to] += 1
    }
    others = found.flatMap { round in
      round.keys.sorted().compactMap { to in round[to].map { by in (to, by) } }
    }
  }

  /// Tells `found` of each way that isn't the first to where it leads: where that is in the order,
  /// and the way. One 50 steps in can't be gone on from.
  private func eachOther(_ found: (_ to: Int, _ by: Way) -> Void) {
    for (place, first) in order.enumerated() where first.steps + 1 < mostSteps {
      for way in 0..<graph.ways(first.state) {
        let by = Way(state: first.state, way: way)
        guard let to = graph.leads(by).map(graph.placed) else { continue }
        let isFirst = to != 0 && order[to].before == place && order[to].way == way
        if !isFirst { found(to, by) }
      }
    }
  }

  /// Goes on to the next of the other runs, if there is one and there are runs left.
  private mutating func compare() {
    guard compared < others.count, runs < Self.comparing(most) else {
      at = nil
      return
    }
    let (to, by) = others[compared]
    let path = path(to: by.state) + [leg(by)]
    at = .comparing(Onward(state: order[to].state, path: path, from: along(path)))
  }

  /// One way on from another run to a state, `step`, ended at `to`: it must be the way the first
  /// run to that state went, and the last where that was.
  private mutating func alike(_ onward: Onward, _ step: [Choice], _ to: Int?) {
    runs += 1
    let way = Way(state: onward.state, way: onward.way)
    let after = Way(state: onward.state, way: onward.way + 1)
    let first = graph.choices(graph.step(way))
    let following = sequence(after: step)
    // Their bounds may differ: a bound that matters gives one run a way the other hasn't.
    guard graph.leads(way) == to, first.map(\.value) == step.map(\.value) else {
      return differ(way, first, Differing(from: onward.from, step: step))
    }
    let another = graph.taken(after)
    guard another == (following != nil) else {
      let one = another ? graph.choices(graph.step(after)) : nil
      return differ(another ? after : way, one, Differing(from: onward.from, step: following))
    }
    if let following {
      var next = onward
      (next.step, next.way) = (following, onward.way + 1)
      at = .comparing(next)
    } else {
      compared += 1
      compare()
    }
  }

  /// Goes on to run two runs to a state again, to be shown: the first to it goes on by its `way`,
  /// with `step` or without it, and `another` differently.
  private mutating func differ(_ way: Way, _ step: [Choice]?, _ another: Differing) {
    let shortest = Differing(from: along(path(to: way.state)), step: step)
    let (sent, ways) = graph.before(way, order: order.lazy.map(\.state))
    let longer = along(path(to: sent) + ways.map(leg))
    // Nothing the shortest run draws would say whether it has the step.
    at = .showing(
      step == nil
        ? Unlike(state: way.state, Differing(from: longer, step: nil), another)
        : Unlike(state: way.state, shortest, another, longer: (longer, graph.leads(way))))
  }

  /// The run sent as `sent` says didn't reach the state its ways led to: each is run to in turn, to
  /// find the first that leads elsewhere.
  private mutating func strayed(_ sent: Stage) {
    ran(sent)
    switch sent {
    case .comparing(let onward): at = .retracing(Retracing(path: onward.path), then: sent)
    case .visiting(let place, _): at = .retracing(Retracing(path: path(place)), then: sent)
    default: break
    }
  }

  /// Counts a run that took none of the ways it was for.
  private mutating func ran(_ sent: Stage) {
    if case .comparing = sent { runs += 1 } else { graph.ran() }
  }

  /// The first ways of a run being retraced ended at `to`: where the last of them led elsewhere
  /// before, two runs to the state before it go on differently.
  private mutating func retraced(_ retracing: Retracing, then: Stage, _ to: Int?) throws(Stopped) {
    ran(then)
    let last = retracing.path[retracing.ways - 1]
    guard graph.leads(last.way) == to else {
      let before = along(Array(retracing.path.prefix(retracing.ways - 1)))
      let step = graph.choices(last.step)
      return differ(last.way, step, Differing(from: before, step: step))
    }
    guard retracing.ways == retracing.path.count else {
      var next = retracing
      next.ways += 1
      at = .retracing(next, then: then)
      return
    }
    // Each led where it did this time, so it's sent again.
    if case .visiting(let place, _) = then { return try goOn(place) }
    at = runs < Self.comparing(most) ? then : nil
  }

  /// One of the runs that show how two went on differently ended at `to`.
  private mutating func showed(_ shown: Unlike, _ drawn: [Choice], _ to: Int?) throws(Stopped) {
    var unlike = shown
    unlike.left.removeFirst()
    unlike.shown.append(Went(taken: places.steps, to: to))
    unlike = unlike.lengthened(drawn) ?? unlike
    at = .showing(unlike)
    guard unlike.left.isEmpty else { return }
    let split = unlike.one.runs.count
    throw Stopped(
      header: "two runs reach one state, then go on differently",
      facts: [
        Fact(key: "state", value: places.text(unlike.state)),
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
    counted(order[order.count - 1].steps, "step", "steps")
  }

  /// `theDeskKeepsItsLimit() passed in every state: 90, the furthest 7 steps in`, and, where the
  /// runs for it ran out, how many of the other runs to a state were compared.
  func passed(_ property: String) -> String {
    let cut =
      compared < everyOther
      ? " · \(grouped(compared)) of \(grouped(everyOther)) other runs to them compared" : ""
    return "\(property) passed in every state: \(grouped(order.count)), the furthest "
      + "\(furthest) in\(cut)"
  }
}
