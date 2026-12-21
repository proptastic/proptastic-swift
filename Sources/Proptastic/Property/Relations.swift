/// Mixed into the run's seed for the streams an earlier draw is drawn afresh from.
let relationsKey: UInt64 = 0x7265_6C61_7465_7300

/// The most relations checked in one failure, so a property of many draws of one type costs at
/// most this many relations' redraws.
let mostRelations = 4

/// How far a later draw's last choice is moved from the earlier draw's to make it follow: a
/// number one more, one less or negated is a choice or a few from it.
let nudges = [0, 1, -1, 2, -2, 3, -3, 4, -4]

/// How a later draw follows an earlier one (decision 193).
enum Relation: Equatable {
  /// `b = a`
  case same
  /// `b = a + 1`
  case next
  /// `b = a - 1`
  case previous
  /// `b = -a`
  case negated

  /// The relation the draw written `later` holds to the one written `earlier`, each as an event
  /// writes it, whole numbers in decimal when `whole`; nil if it holds none of them.
  static func between(_ earlier: String, _ later: String, whole: Bool) -> Relation? {
    if earlier == later { return .same }
    guard whole else { return nil }
    return [.next, .previous, .negated].first { relation in relation.applied(earlier) == later }
  }

  /// What a draw that follows one written `earlier` this way is written as; nil where no number
  /// is, or the relation says nothing new, as `-0` is `0`.
  func applied(_ earlier: String) -> String? {
    if self == .same { return earlier }
    guard let number = Int128(earlier) else { return nil }
    let followed: (partialValue: Int128, overflow: Bool)
    switch self {
    case .next: followed = number.addingReportingOverflow(1)
    case .previous: followed = number.subtractingReportingOverflow(1)
    default: followed = number == 0 ? (0, true) : Int128(0).subtractingReportingOverflow(number)
    }
    return followed.overflow ? nil : String(followed.partialValue)
  }

  /// The relation as the counterexample says it, by the earlier draw's `name`: `a + 1`.
  func said(_ name: String) -> String {
    switch self {
    case .same: name
    case .next: name + " + 1"
    case .previous: name + " - 1"
    case .negated: "-" + name
    }
  }
}

/// What the check of relations knows of a failure's draws: each value, its name, and whether it's
/// kept as it is, as a draw that didn't matter or whose parts are left out is.
struct Related {
  let values: [Any]
  let names: [String?]
  let kept: [Bool]

  /// The relation the draw at `later` holds to the one at `earlier`, if both have names, share a
  /// type, and neither is kept as it is.
  func relation(_ earlier: Int, _ later: Int) -> Relation? {
    let open = { (draw: Int) in !kept[draw] && draw < names.count && names[draw] != nil }
    let (one, other) = (values[earlier], values[later])
    guard open(earlier), open(later),
      ObjectIdentifier(type(of: one)) == ObjectIdentifier(type(of: other))
    else { return nil }
    let whole = one is any FixedWidthInteger
    return Relation.between(eventText(one), eventText(other), whole: whole)
  }
}

/// `value` as an event writes it, every whole number in decimal.
func eventText(_ value: Any) -> String {
  shown(value, raw: true).flat
}

/// A relation to check: the later draw following the earlier one, whose span is drawn afresh.
struct RelatedPair {
  let earlier: Int
  let later: Int
  let relation: Relation
}

/// How a shrunk counterexample's draws relate (decision 193): a later draw of the same type as an
/// earlier one, equal to it, one more or one less, or its negation, said by it on the
/// counterexample line, `a = 0, b = a`, where the failure holds whatever the earlier draw is so
/// long as the later one follows it. The earlier draw is drawn as its simplest value, then afresh
/// `redraws` times, the later one made to follow it and the rest held as shrinking left them; the
/// relation is said when every counted try fails the same way, and at least half are counted.
extension Redrawer {
  /// Each draw said by an earlier one, where a relation holds, as the counterexample says it,
  /// `a + 1`; nil for the others. Only a draw with a name can be said, and only by one with a name.
  func related(_ draws: Related) async -> [String?] {
    let count = draws.values.count
    var said = [String?](repeating: nil, count: count)
    var checked = 0
    for later in 1..<max(count, 1) {
      for earlier in 0..<later {
        guard let relation = draws.relation(earlier, later) else { continue }
        if checked == mostRelations { return said }
        checked += 1
        if await holds(RelatedPair(earlier: earlier, later: later, relation: relation), of: count) {
          said[later] = draws.names[earlier].map(relation.said)
          break
        }
      }
    }
    return said
  }

  /// Whether the property fails the same way every counted time the earlier draw of `pair` is
  /// drawn as its simplest value, then afresh `redraws` times, and the later one follows it, at
  /// least half counted. A try whose later draw can't be made to follow, or that a filter or an
  /// assumption rejects, isn't counted.
  private func holds(_ pair: RelatedPair, of count: Int) async -> Bool {
    let place = UInt64(pair.earlier * count + pair.later)
    var stream = SplitMix64(seed: mixed(shrunk.seed.value ^ relationsKey) &+ place)
    var counted = 0
    for attempt in 0...redraws {
      let seed = attempt == 0 ? nil : stream.next()
      guard let candidate = following(pair, seed) else { continue }
      switch await tried(.replay(candidate)) {
      case .rejected: continue
      case .passed: return false
      case .failed: counted += 1
      }
    }
    return counted >= fewest
  }

  /// The shrunk choices with `pair`'s earlier draw drawn afresh from `seed`, or as its simplest
  /// value where there's none, and its later one made to follow it: a copy of the earlier draw's
  /// new choices, its last moved by a few, the first that draws the value the relation asks; nil
  /// if none does.
  func following(_ pair: RelatedPair, _ seed: UInt64?) -> [Choice]? {
    let shrunkDraws = drawn(choices).spans
    let spans = shrunkDraws.inside(nil, [.draw])
    guard pair.later < spans.count else { return nil }
    let span = spans[pair.earlier]
    let hole = Hole(
      from: shrunkDraws.from(span), to: shrunkDraws.to(span), label: .draw, depth: 0, seed: seed)
    let source = Source.holed(choices, [hole])
    let earlier = eventText(values(source)[pair.earlier])
    let drawn = source.typed
    let draws = drawn.spans.inside(nil, [.draw]).map { span in
      drawn.spans.from(span)..<drawn.spans.to(span)
    }
    guard let wanted = pair.relation.applied(earlier), pair.later < draws.count else { return nil }
    let fresh = Array(drawn.choices[draws[pair.earlier]])
    return nudges.lazy.compactMap { nudge -> [Choice]? in
      guard let copy = nudged(fresh, by: nudge) else { return nil }
      var candidate = drawn.choices
      candidate.replaceSubrange(draws[pair.later], with: copy)
      let values = values(of: candidate).map(eventText)
      let follows = values[pair.later] == wanted && values[pair.earlier] == earlier
      return follows ? candidate : nil
    }.first
  }
}

/// `choices` with the last moved by `nudge`, if it stays within its bound.
func nudged(_ choices: [Choice], by nudge: Int) -> [Choice]? {
  guard let last = choices.last else { return nil }
  let moved =
    nudge < 0
    ? last.value.subtractingReportingOverflow(UInt64(-nudge))
    : last.value.addingReportingOverflow(UInt64(nudge))
  guard !moved.overflow, moved.partialValue <= last.bound else { return nil }
  return choices.dropLast() + [Choice(value: moved.partialValue, bound: last.bound)]
}
