/// How many of the best tries a climb keeps to join to: few, so each is worth joining.
let goodTries = 8

/// A way to make a try: how many it made, and how many of them scored higher than any before.
struct Way {
  var made = 0
  var paid = 0

  /// How often it pays, as if it had once in two tries before any.
  var odds: Double { (Double(paid) + 1) / (Double(made) + 2) }

  mutating func made(higher: Bool) {
    made += 1
    paid += higher ? 1 : 0
  }
}

/// The climb toward one label's highest score (decision 177), step for step as Java's and Rust's.
/// Each of its tries starts from the best so far, in one of two ways: joined to another good one,
/// the best up to a point, then the other from any point, so what each got right adds up and a
/// list gets longer; or with a few choices changed. The way that has been paying off is taken more
/// often. A change of one choice that scored higher is made again, twice as far, until it stops
/// helping, then half as far until there's nothing left of it.
struct Climb {
  /// How the try that's running was made.
  enum Running {
    case join, change
    /// A change that helped, made again: taken whenever there is one, so it has no odds.
    case again
  }

  /// A change of one choice: which, and how far it moved, down as its two's complement.
  struct Moved {
    var at: Int
    var by: Int64
  }

  /// The best tries, the highest score first, and of one score the first found.
  private(set) var good: [(score: Double, choices: [Choice])] = []
  private var join = Way()
  private var change = Way()
  /// Nil once the try's score is known.
  private var running: Running?
  /// The last change of one choice, while it helps.
  var moved: Moved?

  /// The highest score so far, once a try has scored.
  var best: Double { good[0].score }

  /// Keeps a try's score, and learns from it if it's the one this climb made; `drawn` gives its
  /// choices, asked only where it's kept.
  mutating func scored(_ score: Double, _ drawn: () -> [Choice]) {
    settle(higher: !good.isEmpty && score > best)
    let place = good.firstIndex { kept in kept.score < score } ?? good.count
    if place < goodTries {
      good.insert((score, drawn()), at: place)
      good = Array(good.prefix(goodTries))
    }
  }

  /// The next try's choices, once a try has scored.
  mutating func next(_ random: inout Splittable) -> [Choice] {
    settle(higher: false)  // one that said no score, such as a discarded one, didn't help
    let from = good[0].choices
    if from.isEmpty { return [] }
    if let further = further(from) {
      running = .again
      return further
    }
    let joinOdds = join.odds
    if random.nextDouble() * (joinOdds + change.odds) < joinOdds {
      running = .join
      let other = good[below(&random, good.count)].choices
      return joined(&random, from, other)
    }
    running = .change
    return random.nextBoolean() ? changedOne(&random, from) : changedFew(&random, from)
  }

  /// Learns whether the try that's running scored higher than any before it.
  private mutating func settle(higher: Bool) {
    guard let ran = running else { return }
    running = nil
    switch ran {
    case .join: join.made(higher: higher)
    case .change: change.made(higher: higher)
    case .again: break
    }
    moved = moved.map { last in Moved(at: last.at, by: nextMove(last.by, higher, ran == .again)) }
      .flatMap { last in last.by == 0 ? nil : last }
  }

  /// The last change that helped, made again; nil if none did or it's at the choice's end.
  private mutating func further(_ from: [Choice]) -> [Choice]? {
    guard let last = moved, last.at < from.count else { return nil }
    let choice = from[last.at]
    // Where it goes, unwrapped: past 0 or the choice's most, it's gone as far as it can.
    let to = Int128(choice.value) + Int128(last.by)
    if to >= 0, to <= Int128(choice.bound) {
      return with(from, at: last.at, to: UInt64(to))
    }
    moved = nil
    return nil
  }

  private mutating func changedOne(_ random: inout Splittable, _ from: [Choice]) -> [Choice] {
    let at = below(&random, from.count)
    let to = Changed.value(&random, from[at].value, bound: from[at].bound)
    moved = Moved(at: at, by: Int64(bitPattern: to &- from[at].value))
    return with(from, at: at, to: to)
  }

  /// One to three choices changed, as a score may need two to move at once.
  private mutating func changedFew(_ random: inout Splittable, _ from: [Choice]) -> [Choice] {
    moved = nil
    var changing = from
    for _ in 0...random.below(3) {
      let at = below(&random, changing.count)
      changing = with(
        changing, at: at, to: Changed.value(&random, changing[at].value, bound: changing[at].bound))
    }
    return changing
  }
}

/// How far a change of one choice moves next: twice as far while a change made again helps, as
/// far again after a first change helped, half as far once one made again doesn't, and no further
/// after a first that didn't.
func nextMove(_ by: Int64, _ higher: Bool, _ again: Bool) -> Int64 {
  switch (higher, again) {
  // A move too big to double, past a quarter of every bit; but the least long, which Java's
  // `Math.abs` leaves negative, doubles to 0 and so ends.
  case (true, true) where by == .min || by.magnitude < UInt64(Int64.max / 2): return by &* 2
  case (true, _): return by
  case (false, true): return by / 2
  case (false, false): return 0
  }
}

/// The best's choices up to any point, then another's from any point on.
private func joined(_ random: inout Splittable, _ from: [Choice], _ other: [Choice]) -> [Choice] {
  let cut = below(&random, from.count + 1)
  let theirs = below(&random, other.count + 1)
  return Array(from.prefix(cut)) + other[theirs...]
}

/// `choices` with the one at `at` now `to`.
private func with(_ choices: [Choice], at: Int, to: UInt64) -> [Choice] {
  var changed = choices
  changed[at].value = to
  return changed
}

/// One of `count`, as Java's `nextInt(count)`.
private func below(_ random: inout Splittable, _ count: Int) -> Int {
  Int(random.below(Int32(clamping: count)))
}
