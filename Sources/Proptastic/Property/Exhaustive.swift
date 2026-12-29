/// The most values `.exhaustively()` runs (decision 47).
let mostValues = 100_000

/// The most choices one of a small domain's draws takes. A domain whose values go on growing, a
/// set that a repeated element leaves the same size, has sequences each longer than the last, so
/// counting n of them reads about n² choices. Past this, the domain isn't small, whatever its
/// count.
let longestValue = 1_000

/// Each choice sequence `draw` draws from, simplest first, if there are at most `most` and none
/// takes more than `longestValue` choices; else nil (decision 47). The values are found by
/// counting through the choices that draw them, each choice's bound found as it's drawn: all 0
/// first, then the last choice below its bound raised by 1 and those after it dropped, as an
/// odometer turns, until every choice is at its bound. A draw a filter rejects is still a
/// sequence, so a domain that filters most of what it draws isn't small.
func every(_ draw: (Source) -> Void, most: Int) -> [Choices]? {
  var found: [[Choice]] = []
  var prefix: [Choice]? = []
  while let next = prefix {
    let source = Source.replay(next)
    draw(source)
    let drawn = source.drawn
    guard drawn.count <= longestValue else { return nil }
    found.append(drawn)
    guard fits(UInt64(most), after: drawn, found: found.count) else { return nil }
    prefix = sequence(after: drawn)
  }
  return found.map(Choices.init)
}

/// Whether there may be at most `most` sequences, `found` of them so far, `drawn` the last: each
/// choice still takes the values up to its bound in turn, each at least one sequence of its own,
/// so a domain with too many is told by its first few draws, not after counting to `most`.
private func fits(_ most: UInt64, after drawn: [Choice], found: Int) -> Bool {
  var least = UInt64(found)
  for choice in drawn {
    least += min(choice.bound - choice.value, most)
  }
  return least <= most
}

/// The sequence after `drawn`: its last choice below its bound raised by 1, those after it
/// dropped, each read back under whatever bound it's drawn under then; nil after the last.
func sequence(after drawn: [Choice]) -> [Choice]? {
  guard let at = drawn.lastIndex(where: { choice in choice.value < choice.bound }) else {
    return nil
  }
  var next = Array(drawn[...at])
  next[at].value += 1
  return next
}

/// Why `.exhaustively()` refused `property`'s draws: they have too many values.
func tooManyValues(_ property: String) -> String {
  "proptastic: \(property): .exhaustively() runs every value, but its draws have more than "
    + "\(grouped(mostValues)): bound them, or draw them at random"
}

/// `sidesAgree() passed all 24 ways it draws · 2 discarded`: what a pass of every value checked,
/// the discarded ones those a filter or an assumption rejected. It counts ways, as the hint does,
/// since two can draw one value (decision 198).
func passedEvery(_ property: String, ran: Int, discarded: Int) -> String {
  let ways = ran == 1 ? "the 1 way it draws" : "all \(grouped(ran)) ways it draws"
  let discards = discarded == 0 ? "" : " · \(grouped(discarded)) discarded"
  return "\(property) passed \(ways)\(discards)"
}

/// `fee() passed 100 tries · this draws 40 ways: .exhaustively() checks them all`: the hint a
/// random pass gives when its draws have no more ways to go than it tried. A way is a sequence of
/// choices, one try of `.exhaustively()`, and two can draw one value, so it never says values
/// (decision 196).
func exhaustibleHint(_ property: String, tried: Int, ways: Int) -> String {
  "\(property) passed \(counted(tried, "try", "tries")) · this draws "
    + "\(counted(ways, "way", "ways")): .exhaustively() checks them all"
}

extension Property {
  /// Every value its draws take, once each, in place of random tries, after any corpus entries: the
  /// seed draws nothing. Draws with more than 100,000 values are refused, naming the most; a
  /// filter's or an assumption's rejected values count among them. A pass says `<test> passed all
  /// <n> ways it draws`.
  ///
  /// ```swift
  /// await forAll(integers(UInt8.self)).exhaustively().check { byte in
  ///   #expect(UInt8(String(byte)) == byte)
  /// }
  /// ```
  public func exhaustively() -> Self {
    var property = self
    property.exhaustive = true
    return property
  }

  /// Each choice sequence its draws draw from, simplest first, if there are at most `most`.
  func every(most: Int) -> [Choices]? {
    Proptastic.every({ source in _ = draw(source) }, most: most)
  }

  /// Where the tries come from: every state its steps reach, every value or random draws; nil where
  /// there are too many values to run them all, which is said.
  func sources(_ run: Run) -> Sources? {
    var every: [Choices]?
    if exhaustive {
      every = self.every(most: mostValues)
      guard every != nil else {
        run.reporting.say(tooManyValues(run.shown))
        return nil
      }
    }
    var sources = Sources(run, every: every)
    sources.health.allowed = allowed
    if let places {
      let watch = run.watch
      places.goingOn = { drawn, next in watch?.goesOn(drawn, next) }
      sources.visit(places, most: mostRuns ?? mostValues)
    }
    return sources
  }

  /// What a pass says: that it ran every value, or, for a random pass over draws with no more
  /// values than it tried, nor than `.exhaustively()` runs, how to check them all; nil when it
  /// tried nothing, or its tries are steps' runs, which have no `.exhaustively()`.
  func passLine(_ run: Run, _ count: Count, every: [Choices]?) -> String? {
    if every != nil {
      return passedEvery(run.shown, ran: count.tried, discarded: count.discarded)
    }
    guard count.tried > 0, unit == .tries,
      let all = self.every(most: min(count.tried, mostValues))
    else {
      return nil
    }
    return exhaustibleHint(run.shown, tried: count.tried, ways: all.count)
  }
}
