import Testing

@testable import Proptastic

/// How a search ended: what a pass or a stop says, or what a run failed with; whether it passed;
/// and its runs, each way a walk took counted as one.
private struct Found: Equatable {
  let said: String
  let passed: Bool
  let tries: Int
}

private let never = Int.max

/// A run a search asked for, made as a property's run makes it, and how it ended.
private struct Made {
  let source: Source
  let ending: Ending

  init<S>(_ steps: Steps<S>, _ search: inout StateSearch, mayWalk: Bool = true) {
    source = Source.replay(search.next)
    source.followed = search.follows(mayWalk)
    let script =
      steps.asItGoes || source.followed
      ? Script(lent: source) : source.draw(StepsDomain(steps: steps), in: .draw)
    if let by = source.rejected {
      ending = .discarded(by: by)
      return
    }
    do {
      try steps.play(script)
      ending = .passed
    } catch let traced as Proptastic.Traced {
      ending = .failed(traced.fault)
    } catch {
      ending = .discarded(by: "assume")
    }
  }
}

/// Every run a search of `steps` asks for, of at most `most` to visit, walking on after `after` of
/// them, and whether each was followed; `mayWalk` says whether one may, by how many came before.
private func searched<S>(
  _ steps: Steps<S>, most: Int = mostValues, after: Int, mayWalk: (Int) -> Bool = { _ in true },
  _ state: @escaping (S) -> some Hashable
) -> (found: Found, followed: [Bool]) {
  let places = Places()
  var ending = steps
  ending.visiting(places, state)
  var search = StateSearch(places, most: most, walksAfter: after)
  var (tries, followed) = (0, [Bool]())
  do {
    while !search.done {
      let made = Made(ending, &search, mayWalk: mayWalk(followed.count))
      followed.append(made.source.followed)
      if let failed = try told(&search, made, &tries) { return (failed, followed) }
    }
    return (Found(said: search.passed("p"), passed: true, tries: tries), followed)
  } catch {
    return (Found(said: error.message("p", width: 100), passed: false, tries: tries), followed)
  }
}

/// `search` told how `made` went, its runs added to `tries`: what the search failed with, if it did.
private func told(_ search: inout StateSearch, _ made: Made, _ tries: inout Int)
  throws(StateSearch.Stopped) -> Found?
{
  if case .failed(let fault) = made.ending {
    let ways = search.failed(made.source.drawn, fault)
    tries += ways
    let said = "\(fault.message) on \(made.source.choices)"
    return ways > 0 ? nil : Found(said: said, passed: false, tries: tries)
  }
  if let broken = search.broken { return Found(said: broken.message, passed: false, tries: tries) }
  tries += made.ending.ran ? 1 : 0
  tries += try search.went(made.source.taken, ended: made.ending.ran)
  return nil
}

/// A generated model's state: where it is, and how many steps it's taken, which its key hides.
private struct Spot {
  var place = 0
  var steps = 0
}

/// Where a generated model's step leads.
private enum Leads {
  case place(Int)
  case skipped
  case broken
  case throwing
}

private struct Boom: Error {}

/// What a generated model's steps do.
private struct Table {
  var to: [[Leads]]
  /// The ways the first step has, the second's coming after them.
  let first: Int
  /// After how many steps it goes back to 0, whatever its key says; nil where its key says all.
  let trips: Int?

  /// A table of `places` with `ways` on from each.
  init(_ random: inout SplitMix64, places: Int, ways: Int, hidden: Bool) {
    func next(_ bound: Int) -> Int { Int(random.next() % UInt64(bound)) }
    to = (0..<places).map { from in
      (0..<ways).map { _ in
        switch next(24) {
        case 0..<3: .skipped
        case 3..<10: .place((from + 1) % places)
        default: .place(next(places))
        }
      }
    }
    for _ in 0..<max(next(4) - 1, 0) {
      let (place, way) = (next(places), next(ways))
      to[place][way] = next(2) == 0 ? .broken : .throwing
    }
    first = ways / 2
    trips = hidden ? 2 + next(6) : nil
  }

  func take(_ at: inout Spot, _ way: Int) throws {
    switch to[at.place][way] {
    case .place(let to):
      at.steps += 1
      at.place = trips.map { trips in at.steps % trips == 0 } == true ? 0 : to
    case .skipped: try assume(false)
    case .broken: at.place = -1
    case .throwing: throw Boom()
    }
  }

  /// The place a shown run was at, `one(0), two(3), then one(2) → 7`, and where its last step led,
  /// where it took it.
  func goes(_ run: String) throws -> (at: Int, last: Int?) {
    var at = Spot()
    func take(_ step: Substring) throws {
      let way = try #require(Int(step.dropFirst(4).prefix { digit in digit != ")" }))
      try self.take(&at, step.hasPrefix("one") ? way : first + way)
    }
    let parts = run.split(separator: ", ").map { part in part.drop { mark in mark == " " } }
    let last = try #require(parts.last)
    for step in parts.dropLast() where step != "no steps" { try take(step) }
    let before = at.place
    guard last.contains(" → ") else { return (before, nil) }
    try take(last.dropFirst("then ".count))
    return (before, at.place)
  }
}

/// A way that isn't 1, whose draw is discarded, not drawn again as a filter's is.
private struct But1<Ways: Domain>: Domain where Ways.Value == Int {
  let ways: Ways

  func draw(_ source: Source) -> Int {
    let way = source.draw(ways)
    if way == 1 { source.reject(by: "but 1") }
    return way
  }
}

/// The model `seed` generates, and what its steps do: steps drawn ahead or from the state, some
/// discarded, some not allowed; `hidden` where its key leaves out what a step depends on.
private func generated(_ seed: Int, hidden: Bool) -> (steps: Steps<Spot>, table: Table) {
  var random = SplitMix64(seed: UInt64(seed))
  let places = 1 + Int(random.next() % 40)
  let most = Int(random.next() % 6)
  let kind = random.next() % 4
  let gated = Int(random.next() % UInt64(places))
  let table = Table(&random, places: places, ways: 2 * most + 2, hidden: hidden)
  let args = integers(Int.self).atLeast(0).atMost(most)
  let start = steps { Spot() }
  let one: Steps<Spot>
  switch kind {
  case 0: one = start.step("one", args) { at, way in try table.take(&at, way) }
  case 1:
    one = start.step("one", But1(ways: args)) { at, way in try table.take(&at, way) }
  case 2:
    let drawn = fromState { (at: Spot) in
      integers(Int.self).atLeast(0).atMost(at.place % (most + 1))
    }
    one = start.step("one", drawn) { at, way in try table.take(&at, way) }
  default:
    one = start.step("one", args) { at, way in try table.take(&at, way) }
      .when { at in at.place != gated }
  }
  let steps = one.step("two", args) { at, way in try table.take(&at, table.first + way) }
    .invariant("whole") { at in at.place >= 0 }
  return (steps, table)
}

/// Seven places, two ways on from each, then as many picks as the steps so far allow, which the
/// place doesn't show: `most` after each number of steps, by its remainder of 4. `pick` stays there.
private func picking(_ seed: Int) -> (steps: Steps<Spot>, most: [Int]) {
  var random = SplitMix64(seed: UInt64(seed))
  let to = (0..<14).map { _ in Int(random.next() % 7) }
  let most = (0..<4).map { _ in Int(random.next() % 3) }
  let picks = steps { Spot() }
    .step("go", integers(Int.self).atLeast(0).atMost(1)) { at, way in
      at.place = to[2 * at.place + way]
      at.steps += 1
    }
    .step(
      "pick",
      fromState { (at: Spot) in
        integers(Int.self).atLeast(0).atMost(most[at.steps % 4])
      }
    ) { _, _ in }
  return (picks, most)
}

/// `count` switches, each set on or off, as the bits of a number.
private func switches(_ count: Int) -> Steps<Int> {
  steps { 0 }
    .step("set", integers(Int.self).atLeast(0).atMost(count - 1), booleans()) { set, at, on in
      set = on ? set | 1 << at : set & ~(1 << at)
    }
}

/// A ring of six states, two ways on from each to the next, whose `odd`th step, of all the runs',
/// stays where it is.
private func sticking(_ odd: Int) -> Steps<Int> {
  let taken = Seen()
  return steps { 0 }.step("on", booleans()) { at, _ in
    taken.add("")
    if taken.all.count != odd { at = (at + 1) % 6 }
  }
}

/// Runs of `.inEveryState { … }` that walk on, which find what runs from the start do (decision
/// 225).
@Suite struct WalkingOnTests {
  @Test func walkingEndsAsRunsFromTheStartDoOnGeneratedModels() {
    for seed in 0..<30 {
      let steps = generated(seed, hidden: false).steps
      let fromTheStart = searched(steps, after: never, \.place).found
      for after in [0, 30] {
        let walked = searched(steps, after: after, \.place).found
        #expect(walked.said == fromTheStart.said, "model \(seed) after \(after)")
        #expect(!walked.passed || walked.tries == fromTheStart.tries, "model \(seed)")
      }
    }
  }

  @Test func walkingNeverPassesAModelWhoseHiddenStateRunsFromTheStartFind() throws {
    var apart = 0
    for seed in 0..<30 {
      let (steps, table) = generated(seed, hidden: true)
      let fromTheStart = searched(steps, after: never, \.place).found
      for after in [0, 30] {
        let walked = searched(steps, after: after, \.place).found
        #expect(!walked.passed || fromTheStart.passed, "model \(seed) after \(after)")
        guard walked.said.contains("then go on differently") else { continue }
        apart += 1
        try doAsTheySay(walked.said, table)
      }
    }
    #expect(apart > 10)
  }

  /// The two runs `said` shows differ, and both do as they're said to on `table`'s model.
  private func doAsTheySay(_ said: String, _ table: Table) throws {
    let words = said.split { mark in mark.isWhitespace }.joined(separator: " ")
    let start = try #require(words.firstRange(of: "state: ")).upperBound
    let one = try #require(words.firstRange(of: " one run: "))
    let another = try #require(words.firstRange(of: " another: "))
    let end = try #require(words.firstRange(of: " ! "))
    let state = Int(words[start..<one.lowerBound])
    let runs = [
      String(words[one.upperBound..<another.lowerBound]),
      String(words[another.upperBound..<end.lowerBound]),
    ]
    #expect(runs[0] != runs[1], "\(said)")
    for run in runs {
      let went = try table.goes(run)
      #expect(went.at == state, "\(said)")
      let to = run.firstRange(of: " → ").flatMap { arrow in Int(run[arrow.upperBound...]) }
      #expect(went.last == to, "\(said)")
    }
  }

  @Test func walksMakeFewerRunsAndOnceOneHasEveryRunIsFollowed() {
    func made(_ after: Int, mayWalk: (Int) -> Bool = { _ in true }) -> [Int?] {
      let (found, followed) = searched(switches(3), after: after, mayWalk: mayWalk) { set in set }
      let first = followed.firstIndex(of: true)
      #expect(followed[(first ?? followed.count)...].allSatisfy { follows in follows })
      return [found.tries, first, followed.count]
    }
    #expect(made(never) == [296, nil, 296])
    // The two runs at the start aren't sent to a state.
    #expect(made(0) == [296, 2, 256])
    #expect(made(20) == [296, 20, 276])
    // From the first that may walk on, though none after may.
    #expect(made(20) { run in run == 25 } == [296, 25, 296])
  }

  @Test func aWalkIsAsLongAsTheLongestRunFromTheStart() {
    for breaks in [-1, 49, 50, 51] {
      let ring = steps { 0 }.step("on") { at in
        at = (at + 1) % 60
        if at == breaks { throw Boom() }
      }
      let walked = searched(ring, after: 0) { at in at }.found.said
      #expect(walked == searched(ring, after: never) { at in at }.found.said)
    }
  }

  @Test func aRunThatGoesOnTellsAllItDrewAndIsAskedFor() throws {
    let places = Places()
    var steps = switches(3)
    steps.visiting(places) { set in set }
    var search = StateSearch(places, most: mostValues, walksAfter: 0)
    var (told, runs) = ([[Choice]](), 0)
    places.goingOn = { drawn, next in told.append(drawn + next) }
    while !search.done {
      told = []
      let source = Made(steps, &search).source
      runs += told.count
      for choices in told { #expect(source.drawn.map(\.value).starts(with: choices.map(\.value))) }
      try search.went(source.taken, ended: true)
    }
    // Each way walked past a run's first.
    #expect(runs == 296 - 256)
  }

  @Test func aWalkThatTheLimitStopsSaysWhatItFound() {
    let said = searched(switches(5), most: 55, after: 0) { set in set }.found.said
    #expect(said.contains("states so far: 18\n   the furthest: 4 steps in"), "\(said)")
  }

  @Test func onceAWalkFailedTheLimitEndsTheSearchAsItDid() {
    var stopped = 0
    for most in 1..<80 {
      let failed = Seen()
      let adds = steps { 0 }.step("add", integers(Int.self).atLeast(0).atMost(2)) { at, by in
        at = (at + by) % 20
        guard at != 13 else {
          failed.add("unlucky")
          throw Boom()
        }
      }
      let said = searched(adds, most: most, after: 0) { at in at }.found.said
      #expect(failed.all.isEmpty != said.hasPrefix("Boom"), "\(most): \(said)")
      stopped += failed.all.isEmpty ? 1 : 0
    }
    #expect((5..<60).contains(stopped))
  }

  @Test func aRunWhoseWalkFailedIsntMadeAgain() throws {
    let adds = steps { 0 }.step("add", integers(Int.self).atLeast(1).atMost(3)) { at, by in
      at = (at + by) % 20
      if at == 13 { throw Boom() }
    }
    let places = Places()
    var steps = adds
    steps.visiting(places) { at in at }
    var search = StateSearch(places, most: mostValues, walksAfter: 0)
    var (asked, walks, tries) = ([[UInt64]](), 0, 0)
    while !search.done {
      let next = search.next.map(\.value)
      let made = Made(steps, &search)
      #expect(next.isEmpty || !asked.contains(next), "\(next) again")
      asked.append(next)
      if try told(&search, made, &tries) != nil { break }
      if case .failed = made.ending { walks += 1 }
    }
    // Then the shortest run there is, five steps of three choices each.
    #expect(walks > 0)
    #expect(asked.last?.count == 3 * 5)
  }

  @Test func aRunThatStraysOnceIsSentAgain() {
    // How many of the 149 end as with no stray, and the runs they took to find it did: with a
    // limit for them all, with one that's soon reached, and with as many as visiting takes.
    for (most, passes, more) in [
      (mostValues, 123, 310), (20, 117, 268), (19, 99, 142), (14, 68, 0),
    ] {
      let steady = searched(sticking(0), most: most, after: 3) { at in at }.found
      let same = (1..<150).map { odd in
        searched(sticking(odd), most: most, after: 3) { at in at }.found
      }.filter { strayed in strayed.said == steady.said }
      #expect(same.count == passes, "of \(most)")
      #expect(same.reduce(0) { sum, strayed in sum + strayed.tries - steady.tries } == more)
    }
  }

  @Test func aSearchThatFindsRunsApartWithItsLastRunsStillShowsThem() async {
    // As many runs as visiting takes, so as many compare.
    for (seed, most) in [(130, 18), (197, 22), (225, 34), (245, 14)] {
      let issues = Seen()
      await forAll(generated(seed, hidden: true).steps).inEveryState(\.place).limit(most)
        .check(reporting: Reporting(say: issues.add), launch: [:])
      let said = issues.all.first ?? "it passed"
      #expect(said.contains("then go on differently"), "model \(seed): \(said)")
    }
  }

  @Test func theRunShownIsTheShortestWhereThatGoesOnSo() {
    // The walk that took it had gone one(2), one(0), one(0), one(4).
    let said = searched(generated(4, hidden: true).steps, after: 0, \.place).found.said
    #expect(said.contains("one run: one(4), then one(0) → 6\n"), "\(said)")
    // The shortest, one(0), two(0), went on to 3, as the other does.
    let other = searched(generated(0, hidden: true).steps, after: 0, \.place).found.said
    #expect(other.contains("two(0), then two(0) → 0\n"), "\(other)")
    #expect(other.contains("another:\n    one(0), two(0), then two(0) → 3\n"), "\(other)")
  }

  @Test func aRunSaidToHaveNoSuchStepHasNone() throws {
    var none = 0
    for seed in 0..<40 {
      let (steps, most) = picking(seed)
      let said = searched(steps, after: 0, \.place).found.said
      // The line that says what's wrong, then the runs.
      let lines = said.split(separator: "\n").dropFirst()
      let runs = lines.filter { line in line.contains(", then ") }
      guard runs.contains(where: { run in run.hasSuffix("has no such step to take") }) else {
        continue
      }
      none += 1
      let last = try #require(
        runs.compactMap { run in run.split(separator: ", then pick(").last }
          .compactMap { pick in Int(pick.prefix { digit in digit != ")" }) }.only)
      for run in runs {
        let goes = run.split(separator: "go(").count - 1
        let has = !run.hasSuffix("has no such step to take")
        #expect(has == (last <= most[goes % 4]), "model \(seed): \(said)")
      }
    }
    #expect(none > 20)
  }

  @Test func theShortestRunIsShownOnlyWhereItReachesTheState() {
    func choice(_ value: UInt64) -> Choice { Choice(value: value, bound: 9) }
    let shortest = StateSearch.Reaching(choices: [], steps: 0)
    let longer = StateSearch.Reaching(choices: [choice(2)], steps: 1)
    let one = StateSearch.Differing(from: shortest, step: [choice(3)])
    let another = StateSearch.Differing(from: longer, step: [choice(4)])
    // The runs shown in the shortest's place, where it ended at `at`, and at `to` with the step it
    // `drew`.
    func shown(at: Int, to: Int, drew: UInt64 = 3) -> [[Choice]]? {
      var unlike = StateSearch.Unlike(state: 5, one, another, longer: (longer, 7))
      unlike.shown = [.init(taken: [], to: at), .init(taken: ["step"], to: to)]
      return unlike.lengthened(shortest.then([choice(drew)]))?.left
    }
    let instead = [longer.choices, longer.then([choice(3)])] + another.runs
    #expect(shown(at: 5, to: 7) == nil)
    #expect(shown(at: 6, to: 7) == instead)
    #expect(shown(at: 5, to: 8) == instead)
    #expect(shown(at: 5, to: 7, drew: 4) == instead)
  }

  @Test func aRunThatStraysWithTheLastRunsStopsAtTheLimit() {
    // Visiting takes 14 runs; one that strays takes more, to find where.
    var stopped = 0
    for most in 1..<30 {
      for odd in 1..<60 {
        let found = searched(sticking(odd), most: most, after: 3) { at in at }.found
        guard found.said.contains("runs didn't reach every state") else { continue }
        #expect(!found.passed)
        stopped += 1
      }
    }
    #expect(stopped > 0)
  }

  @Test func asManyOthersAreKeptAsThereAreRunsToCompareWhateverTheLimit() throws {
    // Given 200,000 runs, once each of 400 states has been gone on from by 300 ways.
    let places = Places()
    var search = StateSearch(places, most: 2 * mostValues, walksAfter: .max)
    for state in 0..<400 {
      for way in 0..<300 {
        places.graph.took(state, [Choice(value: UInt64(way), bound: 299)], to: (state + way) % 400)
      }
    }
    for _ in 0..<2 {
      places.ended(at: 0, after: [])
      try search.went([], ended: true)
    }
    #expect(search.others.count == 250 * 400)
    #expect(search.passed("p").hasSuffix(" · 0 of 119,601 other runs to them compared"))
  }
}
