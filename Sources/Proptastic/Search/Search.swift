/// The coverage-guided search inside `check` (decision 69, the `search` binding, E21), in place of
/// a property's random tries when `fuzz` arms it. Each input is a kept one's choices changed
/// (`Changes`), the newer kept inputs likelier, one in three also taking a value the code compared
/// with (`Comparisons`); one input in sixteen is drawn afresh, so the search keeps the random
/// tries' reach. An input is kept when it reaches a feature none before it did, an edge of the
/// covered code at its count's bucket, whether a filter or an assumption let it through or not:
/// the probes count only the covered modules, never proptastic's own, so what the search keeps is
/// decided by the code the person can act on alone (decision 170). It runs until its time is up,
/// it's stopped, it's made the tries it may, or an input fails.
///
/// The counters are the process's, so every input runs between a reset of them and a snapshot,
/// one at a time, and the search runs one property in a process of its own.
struct Search {
  /// One input in sixteen is drawn afresh.
  static let fresh = 16

  /// How often a search says how it's going.
  static let every = Duration.seconds(1)

  /// What a search is given: the seed of its changes, how long and how many tries it may take,
  /// the probes it reads, and where it says how it's going.
  struct Plan {
    var seed: UInt64
    /// How long it may run; nil runs it until it's stopped.
    var budget: Duration?
    /// How many tries it may make; nil for no limit.
    var most: Int?
    var probes: any Probes
    /// What watches the inputs it runs for one that hangs.
    var watched: Watched?
    /// Whether it's been told to stop.
    var stopping: () -> Bool = { false }
    /// Says how it's going, about each second.
    var progress: (Progress) -> Void = { _ in }
    /// The time since some fixed point, which the search measures its budget by.
    var elapsed: () -> Duration = Search.clock()
  }

  /// An input that failed: its choices, and what it said.
  struct Failed {
    var choices: Choices
    var fault: Fault
  }

  /// How a search ended: the input that failed, if one did; its last progress; and the inputs it
  /// kept, each with how many features it was the first to reach.
  struct Ended {
    var failed: Failed?
    var progress: Progress
    var kept: [Choices]
    var reached: [Int]
  }

  let plan: Plan
  private var random: Splittable
  private var features = Features()
  private var comparisons = Comparisons()
  private var kept: [Input] = []
  private var reached: [Int] = []
  private var tries = 0
  private var valid = 0
  /// The counts after an input, kept from one to the next.
  private var counts: [UInt8] = []

  init(_ plan: Plan) {
    self.plan = plan
    random = Splittable(seed: plan.seed)
  }

  /// A clock's time since it was made.
  static func clock() -> () -> Duration {
    let started = ContinuousClock.now
    return { .now - started }
  }

  /// Searches from `seeds`, the inputs kept before and the corpus's entries, running each input
  /// through `each`, with its number in the search, from 1, until the search ends. `each` draws
  /// the input, then runs the check inside `comparing`, so the comparisons kept are the check's,
  /// never the draw's.
  mutating func run(
    from seeds: [Choices], _ each: (Source, Comparing, Int) async -> Ending
  ) async -> Ended {
    let started = plan.elapsed()
    var said = started
    // What was kept before runs even once the search is stopped, but counts toward its tries,
    // as progress counts them, so a search of so many tries makes exactly that many.
    for seed in seeds.prefix(triesLeft) {
      if let failed = await one(.replay(seed), .choices(seed), each) { return ended(failed) }
    }
    while !over(since: started) {
      let (source, held) = next()
      if let failed = await one(source, held, each) { return ended(failed) }
      if plan.elapsed() - said >= Self.every {
        plan.progress(progress)
        said = plan.elapsed()
      }
    }
    return ended(nil)
  }

  /// Whether the search is over: stopped, out of time, or out of tries.
  private func over(since started: Duration) -> Bool {
    let outOfTime = plan.budget.map { budget in plan.elapsed() - started >= budget } ?? false
    return plan.stopping() || outOfTime || triesLeft == 0
  }

  /// How many more tries it may make.
  private var triesLeft: Int {
    plan.most.map { most in max(0, most - tries) } ?? .max
  }

  /// A kept input changed, or every so often, or before any is kept, a fresh one.
  private mutating func next() -> (Source, Held) {
    if kept.isEmpty || tries % Self.fresh == 0 {
      let (source, noted) = (Source.random(random.nextLong()), Noted())
      source.noted = noted
      return (source, .noted(noted))
    }
    // The newer an input, the likelier: what was kept last is where the search last got further.
    let skew = random.nextDouble()
    let index = kept.count - 1 - Int(Double(kept.count) * skew * skew)
    var mutated = Changes.mutated(kept[index], among: kept, &random)
    if !comparisons.isEmpty && random.below(3) == 0 {
      mutated = comparisons.put(into: mutated, &random)
    }
    let written = mutated.written
    return (.replay(written), .choices(written))
  }

  /// Runs one input: what it failed with, if it did, else nil, keeping it if it reached a feature
  /// none before it did, as a filter's rejection is kept for what it reached too.
  private mutating func one(
    _ source: Source, _ held: Held, _ each: (Source, Comparing, Int) async -> Ending
  ) async -> Failed? {
    let comparing = Comparing(plan.probes, plan.watched)
    plan.watched?.starts(held)
    defer { plan.watched?.timed(false) }
    plan.probes.reset()
    let ending = await each(source, comparing, tries + 1)
    plan.probes.snapshot(into: &counts)
    comparisons.add(comparing.taken)
    tries += 1
    switch ending {
    case .failed(let fault): return Failed(choices: source.choices, fault: fault)
    case .passed: valid += 1
    case .discarded: break
    }
    let added = features.add(counts)
    if added > 0 {
      kept.append(Input(drawn: source))
      reached.append(added)
    }
    return nil
  }

  /// How it's going now.
  var progress: Progress {
    Progress(
      tries: tries, valid: valid, kept: kept.count, features: features.count,
      edges: features.edges, loaded: plan.probes.loaded)
  }

  private func ended(_ failed: Failed?) -> Ended {
    Ended(failed: failed, progress: progress, kept: kept.map(\.written), reached: reached)
  }
}

extension Search {
  /// How a search is going: tries run, those no filter or assumption rejected, inputs kept, the
  /// features they reached (an edge at a count's bucket), the edges reached, and the edges loaded.
  struct Progress: Equatable {
    var tries: Int
    var valid: Int
    var kept: Int
    var features: Int
    var edges: Int
    var loaded: Int

    /// The counts, in the order protocol 1's `PROGRESS` says them (decision 70).
    var counts: [Int] { [tries, valid, kept, features, edges, loaded] }
  }

  /// Where a check's comparisons are kept: armed just while it runs, so those of the draw before
  /// it, proptastic's own, aren't among them.
  final class Comparing {
    private let probes: any Probes
    private let watched: Watched?
    /// The comparisons the check made, the first 64 each time it ran.
    private(set) var taken: [Compare] = []

    init(_ probes: any Probes, _ watched: Watched? = nil) {
      self.probes = probes
      self.watched = watched
    }

    /// Runs `check` with the comparisons armed, and takes them once it returns or throws, the
    /// input timed from its start.
    func during(_ check: () throws -> Void) rethrows {
      watched?.timed(true)
      probes.armCompares(true)
      defer {
        taken += probes.takeCompares()
        probes.armCompares(false)
      }
      try check()
    }
  }
}
