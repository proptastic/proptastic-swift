/// Mixed into the run's seed for the streams a part is drawn afresh from.
let partsKey: UInt64 = 0x7061_7274_735F_6F66

/// Mixed into the run's seed for the streams what's beside a part is drawn afresh from.
let besideKey: UInt64 = 0x6265_7369_6465_7331

/// Mixed into the run's seed for the stream the parts are drawn afresh from together.
let togetherKey: UInt64 = 0x746F_6765_7468_6572

/// The most parts checked in one failure, the outermost first: so a long array's elements, or its
/// elements' fields, cost at most this many parts' redraws.
let mostParts = 16

/// A part that didn't matter: where it is in the choices, and its draw and the way to it in the
/// draw's value as the failure shows it.
struct FoundPart {
  let hole: Hole
  let draw: Int
  let way: [Int]

  /// Whether the span `span` is inside this part, so is left out with it.
  func holds(_ spans: Spans, _ span: Int) -> Bool {
    hole.from <= spans.from(span) && spans.to(span) <= hole.to
  }
}

/// Where a try drawn afresh changed the values as the failure shows them.
enum PartChange: Equatable {
  /// Nowhere.
  case nothing
  /// One item of one draw, which can be left out.
  case item(draw: Int, way: [Int])
  /// More than one item, or the whole of a draw, which no item stands for.
  case more
}

/// Which parts of a shrunk counterexample's values mattered (decision 192): decision 60's check
/// taken inside a value. Each field of a struct or a tuple, and each element of an array, is drawn
/// as its simplest value, then afresh `redraws` times, everything else held as shrinking left it; a
/// part for which every counted try still fails the same way, and which only ever changed that part
/// of the value as the failure shows it, didn't matter, and the counterexample leaves it out:
/// `[_, _, 0]`, `Trade(symbol: _, quantity: 2)`. Parts that each didn't matter alone are drawn
/// afresh together once more, and are left out only if the failure holds for any of them at once.
///
/// What's left out has to be the part's alone (decision 217). `lists(versions)`, each version made
/// from a major and a minor number, shows one item for both: where only the minor didn't matter,
/// `[_]` would say any version fails. So everything beside the part is drawn afresh as well, and an
/// item that changes then is kept.
extension Redrawer {
  /// Each draw's parts that didn't matter, as ways into its value as the failure shows it. None
  /// inside the draws at `free`, which didn't matter at all: `fails for any:` names them, and
  /// they keep their whole value.
  func partsLeftOut(besides free: [Int] = []) async -> [[[Int]]] {
    let (values, spans) = drawn(choices)
    let forms = values.map { value in shown(value) }
    let draws = spans.inside(nil, [.draw])
    let freeDraws = free.map { draw in draws[draw] }
    let inFree = { (span: Int) in
      freeDraws.contains { draw in
        spans.from(draw) <= spans.from(span) && spans.to(span) <= spans.to(draw)
      }
    }
    var found: [FoundPart] = []
    for span in partSpans(spans).filter({ span in !inFree(span) })
    where !found.contains(where: { part in part.holds(spans, span) }) {
      let hole = hole(spans, span)
      let stream = SplitMix64(seed: mixed(shrunk.seed.value ^ partsKey) &+ UInt64(span))
      let itsOwn = SplitMix64(seed: mixed(shrunk.seed.value ^ besideKey) &+ UInt64(span))
      if let part = await freePart(hole, stream, forms),
        ownsItsItem(part, beside(spans, span), itsOwn, forms)
      {
        found.append(part)
      }
    }
    if found.count > 1, await !together(found) { found = [] }
    var ways = Array(repeating: [[Int]](), count: forms.count)
    for part in found { ways[part.draw].append(part.way) }
    return ways
  }

  /// The spans that are parts of a value, outermost first: each field of a record and each element
  /// of an array. A set's elements, a dictionary's entries and a string's characters aren't, as
  /// their order or their text isn't theirs alone to change, nor the property's own draws, which
  /// decision 60 checks.
  func partSpans(_ spans: Spans) -> [Int] {
    let parts = (0..<spans.count).filter { span in
      guard spans.length(span) > 0, let parent = spans.parent(span) else { return false }
      switch spans.label(span) {
      case .field: return true
      case .element: return spans.label(parent) == .list
      default: return false
      }
    }
    // A stable sort: parts as deep keep their order.
    let outermost = parts.sorted { one, other in spans.depth(one) < spans.depth(other) }
    return Array(outermost.prefix(mostParts))
  }

  /// The span `span` as a hole, drawn as its simplest value.
  private func hole(_ spans: Spans, _ span: Int) -> Hole {
    Hole(
      from: spans.from(span), to: spans.to(span), label: spans.label(span),
      depth: spans.depth(span))
  }

  /// What's beside `span` in its draw, in the order drawn: at each span it's inside, the other
  /// spans that one holds.
  private func beside(_ spans: Spans, _ span: Int) -> [Hole] {
    let around = sequence(first: span) { inner in spans.parent(inner) }.dropFirst()
    return (0..<spans.count).filter { other in
      guard let outer = spans.parent(other) else { return false }
      return around.contains(outer) && other != span && !around.contains(other)
    }.map { other in hole(spans, other) }
  }

  /// Whether the item `part` changed is its alone: with everything `beside` it drawn afresh,
  /// `redraws` times from `stream`, the item reads as in `forms` each time, at least half of them
  /// drawn. The body isn't run: only what the draws make is asked.
  private func ownsItsItem(
    _ part: FoundPart, _ beside: [Hole], _ stream: SplitMix64, _ forms: [Spelled]
  ) -> Bool {
    var stream = stream
    var counted = 0
    let item = forms[part.draw].part(ArraySlice(part.way))
    for _ in 0..<redraws {
      let source = Source.holed(
        choices,
        beside.map { hole in
          var afresh = hole
          afresh.seed = stream.next()
          return afresh
        })
      let values = values(source)
      guard source.rejected == nil, source.refusal == nil else { continue }
      guard shown(values[part.draw]).part(ArraySlice(part.way)) == item else { return false }
      counted += 1
    }
    return counted >= fewest
  }

  /// The part at `hole`, if it didn't matter: drawn as its simplest value, then afresh `redraws`
  /// times from `stream`, every counted try failed the same way, at least half counted, and each
  /// that changed the values changed only the one item, the same in each.
  private func freePart(_ hole: Hole, _ stream: SplitMix64, _ forms: [Spelled]) async -> FoundPart?
  {
    var stream = stream
    var counted = 0
    var place: PartChange = .nothing
    // The part's simplest value first, which shrinking passed by where it could, then fresh ones.
    for attempt in 0...redraws {
      var redrawn = hole
      redrawn.seed = attempt == 0 ? nil : stream.next()
      switch await tried(with: [redrawn]) {
      case .rejected: continue
      case .passed: return nil
      case .failed(let values):
        counted += 1
        let changed = changed(forms, values.map { value in shown(value) })
        if changed == .more || (changed != .nothing && place != .nothing && changed != place) {
          return nil
        }
        if changed != .nothing { place = changed }
      }
    }
    guard case .item(let draw, let way) = place, counted >= fewest else { return nil }
    return FoundPart(hole: hole, draw: draw, way: way)
  }

  /// Where `redrawn` changed `forms`, each draw's value as the failure shows it.
  func changed(_ forms: [Spelled], _ redrawn: [Spelled]) -> PartChange {
    guard forms.count == redrawn.count else { return .more }
    let differing = zip(forms, redrawn).enumerated().compactMap { draw, pair in
      pair.0.differs(pair.1).map { way in (draw, pair.0, way) }
    }
    guard let (draw, form, way) = differing.first else { return .nothing }
    guard differing.count == 1, let item = form.elidable(way) else { return .more }
    return .item(draw: draw, way: item)
  }

  /// Whether the parts `found`, drawn afresh all at once, `redraws` times, still fail the same way
  /// every counted time, at least half of them counted.
  private func together(_ found: [FoundPart]) async -> Bool {
    var stream = SplitMix64(seed: mixed(shrunk.seed.value ^ togetherKey))
    var counted = 0
    for _ in 0..<redraws {
      let holes = found.map { part in
        var hole = part.hole
        hole.seed = stream.next()
        return hole
      }
      switch await tried(with: holes) {
      case .rejected: continue
      case .passed: return false
      case .failed: counted += 1
      }
    }
    return counted >= fewest
  }

  /// One try of the property on the shrunk choices with each of `holes` drawn afresh.
  func tried(with holes: [Hole]) async -> Redrawn {
    await tried(.holed(choices, holes))
  }
}
