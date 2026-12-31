/// The choice sequence a try draws from. Every domain asks its source for choices, unsigned whole
/// numbers up to a bound, and for nothing else: so the choices replay a try exactly, a shrinker
/// can work on the numbers without knowing the domains, and the files keep one text for any input
/// (`counterexamples.choices` in the contract). A choice of 0 is always the simplest value a
/// domain draws: a list's end, a number's 0. It is also the handle a custom domain draws with:
/// `domain { source in Trade(quantity: source.draw(quantities)) }`.
public final class Source {
  /// Where a try's choices come from.
  enum Origin {
    /// Drawn afresh, leaning to small values and the largest, where bugs live.
    case random(SplitMix64)
    /// Read back from choices a try drew, each clamped to the bound it's drawn under now, then 0.
    case replay([Choice], next: Int)
    /// Read back by the branches a try drew, each branch's draws from its own choices.
    case branches(BranchReplay)
  }

  var origin: Origin
  /// The choices drawn so far, each with its bound.
  private(set) var drawn: [Choice] = []
  /// Where each choice is noted as it's drawn, for a search that may have to say what an input that
  /// hangs has drawn.
  var noted: Search.Noted?
  /// The choices a lean wrote ahead, the next last: the flags and choices drawn next are these.
  private var written: [UInt64] = []
  /// Each draw's span, kept only on a replay the shrinker asks for.
  private var recorder: Recorder?
  /// The parts of a replay to draw afresh, each where its span opens (decision 192).
  var holes: [Hole] = []
  /// The part a replay is drawing afresh now, if one is.
  var inside: InsideHole?
  /// The draws that found an edge their domain's plain path also draws, and the plain choices.
  private var plainly = Forms()
  /// The draws whose plain path drew one of their domain's edges, and the edge's choices.
  private var edgeForms = Forms()
  /// Whether this draws only to check what other choices draw, so says no forms of its own.
  private var checking = false
  /// Why a domain drawn from this source has no values, the first one said: what the property
  /// reports in place of running.
  private(set) var refusal: String?
  /// What rejected this try's input, `a filter` that found no value it keeps: the try is
  /// discarded, as `assume` discards one, and counts toward giving up.
  private(set) var rejected: String?
  /// What the try drew up to what rejected it.
  private var typedUntilRejected: Typed?
  /// Whether this draws an input again for its pin line, noting what `.writtenAs(…)` says of each
  /// value, so a passing try never asks a form.
  var noting = false
  /// The sized values drawn so far, for the statistics' `sizes` table (decision 100).
  var measured = Measured()
  /// Whether it drew a value in a region's zone, whose rules a tz database gives (decision 91).
  var drewRegionZone = false
  /// The values filters drew so far, and those they rejected, for the `filter` health check.
  var filtered = (drew: 0, rejected: 0)
  /// What `.writtenAs(…)` said of each value drawn, while noting.
  var notes: [Note] = []
  /// The hints a value's leaves took, replayed for a law's later draws, then a near draw's hint
  /// (decision 171): each for the first leaf drawn that has a neighbour of what it drew.
  private var hints: [UInt64] = []
  /// How many of `hints` leaves have taken.
  private var hinted = 0
  /// For each choice an integer was drawn in alone, the range it was drawn from: how a search
  /// puts a number the code compared with into the choice that draws it (decision 71).
  var encodings: [Int: Whole] = [:]
  /// Each whole number that can trade an amount, by its choice's place: with which others.
  var amounts: [Int: Amount] = [:]
  /// Where each day drawn from its place is, a time on it drawn next, kept only where spans are.
  private var days: [Int] = []
  /// Which steps a run being drawn picks from.
  var swarm = Swarm()

  /// Whether a search over every state follows a run of steps drawn from this, so they're drawn as
  /// the run goes.
  var followed = false

  /// Whether its choices are drawn afresh, not read back: what a pass may say how sure it is from.
  var afresh: Bool {
    if case .random = origin { return true }
    return false
  }

  /// Fresh choices from `seed`: the same seed draws the same choices.
  static func random(_ seed: UInt64) -> Source {
    Source(origin: .random(SplitMix64(seed: seed)))
  }

  /// Choices read back from `choices`, as a saved counterexample or a corpus entry replays them. A
  /// value past the bound it's drawn under now is clamped to that bound, and every choice past the
  /// last is 0, so choices from older domains still draw an input.
  static func replay(_ choices: Choices) -> Source {
    replay(choices.choices)
  }

  /// Choices read back from `choices`, as `replay` reads a text's.
  static func replay(_ choices: [Choice]) -> Source {
    Source(origin: .replay(choices, next: 0))
  }

  /// Choices read back from `choices`, as `replay` reads them, with `hints` for the leaves that
  /// have a neighbour of what they drew, in order.
  static func replay(_ choices: [Choice], hints: [UInt64]) -> Source {
    let source = replay(choices)
    source.hints = hints
    return source
  }

  /// Has a run that's followed read `step` once it has read the choices it was given.
  func goOn(_ step: [Choice]) {
    origin = .replay(step, next: 0)
  }

  /// The next hint, for a leaf that has a neighbour of what it drew, if one is left: which
  /// neighbour it draws.
  var hint: UInt64? { hinted < hints.count ? hints[hinted] : nil }

  /// Says a leaf took the hint, drawing the neighbour it says.
  func tookHint() {
    hinted += 1
  }

  /// Whether leaves took every hint, the last too.
  var tookEveryHint: Bool { hinted == hints.count }

  /// Choices read back from `choices`, as `replay` reads them, keeping each draw's span: what the
  /// shrinker's candidates are drawn from, so it can work on whole elements.
  static func spanned(_ choices: [Choice]) -> Source {
    spanned(.replay(choices, next: 0))
  }

  /// A tree of branches read back, keeping each draw's span: a candidate the shrinker made by
  /// changing the tree's shape.
  static func branched(_ tree: Branches) -> Source {
    spanned(.branches(BranchReplay(tree)))
  }

  private static func spanned(_ origin: Origin) -> Source {
    let source = Source(origin: origin)
    source.recorder = Recorder()
    return source
  }

  private init(origin: Origin) {
    self.origin = origin
  }

  /// How many choices have been drawn: where the next draw's first choice goes.
  package var mark: Int { drawn.count }

  /// The choices drawn from `mark` on.
  func drawn(since mark: Int) -> [Choice] {
    Array(drawn[mark...])
  }

  /// Opens a span labelled `label` at `from`, the next choice unless said, inside the span open
  /// now: what `close` ends. A source that keeps no spans gives none, which closes as nothing.
  package func open(_ label: Label, from: Int? = nil) -> Int? {
    let from = from ?? mark
    guard let span = recorder?.open(label, from: from) else { return nil }
    openHole(span, label, from: from)
    if label == .branch, case .branches(let tree) = origin { tree.opened(span) }
    return span
  }

  /// How many spans `span` is inside, where this source keeps spans.
  func depth(_ span: Int) -> Int? {
    recorder?.depth(span)
  }

  /// Ends `span`, which `open` gave, after the last choice drawn.
  package func close(_ span: Int?) {
    guard let span else { return }
    recorder?.close(span, at: mark)
    if let recorder, case .branches(let tree) = origin { tree.closed(recorder.isClosed) }
    if let hole = inside, let closed = recorder?.isClosed(hole.span) { closeHole(closed) }
  }

  /// A value of `domain` in a span labelled `label`, from `from`, the next choice unless said.
  package func draw<D: IntoDomain>(_ domain: D, in label: Label, from: Int? = nil) -> D.Value {
    let span = open(label, from: from)
    defer { close(span) }
    return draw(domain)
  }

  /// Says that the edge drawn from `mark` on is what its domain's plain path draws from
  /// `drawing`, which `checked` gave: so shrinking orders it by that value, and can go on from
  /// there to a smaller one.
  package func plainly(from mark: Int, _ drawing: [Choice]?) {
    if let drawing {
      plainly.said(from: mark, to: self.mark, drawing)
    }
  }

  /// Says that the value its domain's plain path drew from `mark` on is one of its edges, which
  /// `drawing`, which `checked` gave, draws: so shrinking can go on among the edges.
  func asEdge(from mark: Int, _ drawing: [Choice]?) {
    if let drawing {
      edgeForms.said(from: mark, to: self.mark, drawing)
    }
  }

  /// The choices `domain` draws `value` from, each with its bound, if `from` draws it, as `same`
  /// tells values apart: checked by drawing it, so choices that draw anything else, or none, say
  /// nothing. Nil while this source is itself checking.
  package func checked<D: Domain>(
    _ domain: D, draws value: D.Value, from: [UInt64]?, same: (D.Value, D.Value) -> Bool
  ) -> [Choice]? {
    guard let from, !checking else { return nil }
    let choices = from.map { value in Choice(value: value, bound: .max) }
    let check = Source(origin: .replay(choices, next: 0))
    check.checking = true
    return same(domain.draw(check), value) ? check.drawn : nil
  }

  /// The choices drawn so far, with their spans, and the other ways the draws said to draw the
  /// same values.
  var typed: Typed {
    Typed(
      choices: drawn, spans: recorder?.spans(end: mark) ?? Spans(),
      plain: plainly.replaced(drawn), asEdges: edgeForms.replaced(drawn),
      amounts: amounts, days: days)
  }

  /// Says that the last choice drawn is a day's place, and that the next is a time on it, so the
  /// shrinker can lower the day and raise the time together (decision 227).
  func timeFollows() {
    if recorder != nil { days.append(mark - 1) }
  }

  /// Discards this try, `by` saying what rejected it; the first said is kept, and what the try
  /// drew up to it.
  package func reject(by: String) {
    if rejected == nil { typedUntilRejected = typed }
    rejected = rejected ?? by
  }

  /// What the try drew, with its spans, up to what rejected it, if anything did: a draw goes on
  /// past a filter that gave up, but the try ended there, and the shrinker reads a rejected
  /// candidate's choices as every edition's try left them (decision 183).
  var drew: Typed { typedUntilRejected ?? typed }

  /// The choices of `drew`: what a search that goes on from them reads after each run.
  var taken: [Choice] { typedUntilRejected?.choices ?? drawn }

  /// Stops the run, `reason` saying why, as a domain's refusal would: what a domain says when
  /// it finds a bug in itself, rather than hand the property a value it never asked for. The first
  /// said is kept.
  func stop(because reason: String) {
    refusal = refusal ?? reason
  }

  /// A value of `domain`, drawn from this try's choices.
  ///
  /// ```swift
  /// struct Order {
  ///   let quantity: Int
  ///   let filled: Int
  /// }
  ///
  /// let orders = domain { source in
  ///   let quantity = source.draw(integers(Int.self).atLeast(1).atMost(10))
  ///   return Order(quantity: quantity, filled: source.draw(integers(Int.self).atMost(quantity)))
  /// }
  /// await forAll(orders).check { order in #expect(order.filled <= order.quantity) }
  /// ```
  public func draw<D: IntoDomain>(_ domain: D) -> D.Value {
    let domain = domain.asDomain
    refusal = refusal ?? (domain as? any Refusing)?.refusal
    return domain.draw(self)
  }

  /// The choices drawn so far, each with its bound.
  var choices: Choices { Choices(drawn) }

  /// A choice in `0...bound`. Drawn at random it is the bound one time in 16; else up to 3, up to
  /// 255, or any, each a third of the rest.
  package func choice(_ bound: UInt64) -> UInt64 {
    if let value = writtenAhead(bound) {
      return record(value, bound)
    }
    let value: UInt64
    switch origin {
    case .random(var random):
      value = leaning(&random, bound)
      origin = .random(random)
    case .replay, .branches:
      value = replayed(bound)
    }
    return record(value, bound)
  }

  /// A choice in `0...bound` that, drawn at random, is as likely to be any one as another: for
  /// picking among equals, where leaning to small ones would weigh the first more. It's kept as
  /// any choice is, so it replays and shrinks the same way.
  package func even(_ bound: UInt64) -> UInt64 {
    let value: UInt64
    switch origin {
    case .random(var random):
      value = random.upTo(bound)
      origin = .random(random)
    case .replay, .branches:
      value = replayed(bound)
    }
    return record(value, bound)
  }

  /// A choice in `0...bound` drawn as `even` draws one, but at random one of `likely`, each at
  /// most `bound`, with chance `chance`: a range's ends, where bugs live.
  func evenOr(_ bound: UInt64, likely: [UInt64], chance: Double) -> UInt64 {
    let value: UInt64
    switch origin {
    case .random(var random):
      value =
        random.unit() < chance
        ? likely[Int(random.upTo(UInt64(likely.count - 1)))] : random.upTo(bound)
      origin = .random(random)
    case .replay, .branches:
      value = replayed(bound)
    }
    return record(value, bound)
  }

  /// A choice of 0 or 1, kept as `1/1` or `0/1`: drawn at random, true with chance `chance`.
  package func flag(_ chance: Double) -> Bool {
    if let value = writtenAhead(1) {
      return record(value, 1) == 1
    }
    let value: UInt64
    switch origin {
    case .random(var random):
      value = random.unit() < chance ? 1 : 0
      origin = .random(random)
    case .replay, .branches:
      value = replayed(1)
    }
    return record(value, 1) == 1
  }

  /// A choice in `0...bound`, `bound` up to 128 bits wide, drawn as `wider` draws one: at random
  /// the near end with its chance where there's one, and one of `widths` one try in 16, where
  /// there are any.
  func wide(_ bound: UInt128, near: (index: UInt128, chance: Double)?, widths: [UInt128])
    -> UInt128
  {
    let bound = limbs(of: bound)
    let near = near.map { near in
      Near(limbs: limbs(of: near.index, count: bound.count), chance: near.chance)
    }
    let widths = widths.map { width in limbs(of: width, count: bound.count) }
    return number(of: wider(bound, near: near, widths: widths))
  }

  /// The index `whole` draws a number by, for a range one choice holds: as `wide` draws it, its
  /// near end and widths worked out only where the draw is at random and may land on them.
  func whole(_ whole: Whole) -> UInt64 {
    let bound = UInt64(whole.bound)
    let value: UInt64
    switch origin {
    case .random(var random):
      value = oneAtRandom(&random, bound, whole)
      origin = .random(random)
    case .replay, .branches:
      value = replayed(bound)
    }
    return record(value, bound)
  }

  /// A choice in `0...bound`, `bound` as wide as it needs, as its 64-bit limbs, the most
  /// significant first, the first not 0 unless it's the only one: kept as one 64-bit choice for
  /// each (decision 87). Each choice's bound is `bound`'s own 64 bits at that place while every
  /// choice before it equals `bound`'s, else 2^64-1, so the choices' order is the index's. At
  /// random the index is drawn whole, leaning as `choice` leans, and is `near` with its chance;
  /// and one of `widths`, each as many limbs and at most `bound`, one try in 16 besides: a whole
  /// number's widths, where narrowing and overflow break (decision 149).
  func wider(_ bound: [UInt64], near: Near?, widths: [[UInt64]]) -> [UInt64] {
    let drawn: [UInt64]
    switch origin {
    case .random(var random):
      drawn = atRandom(&random, bound, near: near, widths: widths)
      origin = .random(random)
    case .replay(let choices, let next):
      drawn = bound.indices.map { place in
        next + place < choices.count ? choices[next + place].value : 0
      }
      origin = .replay(choices, next: next + bound.count)
    case .branches(let tree):
      drawn = tree.limbs(bound)
    }
    var onBound = true
    return bound.indices.map { place in
      let limbBound = onBound ? bound[place] : .max
      let kept = record(min(drawn[place], limbBound), limbBound)
      onBound = onBound && kept == bound[place]
      return kept
    }
  }

  /// Whether a domain draws one of its edges this time: at random, with chance `chance`. Unlike a
  /// `flag`, it's kept with itself as its bound, `0/0` or `1/1`: a replay and the shrinker read it
  /// as a flag, but turning each choice up to its bound never turns a `0/0`, so each value is run
  /// once, by the plain path (Java's `edge`).
  package func edge(_ chance: Double) -> Bool {
    let value: UInt64
    switch origin {
    case .random(var random):
      value = random.unit() < chance ? 1 : 0
      origin = .random(random)
    case .replay, .branches:
      value = replayed(1)
    }
    return record(value, value) == 1
  }

  /// A choice in `0...bound` drawn as `choice` draws one, but at random one of `likely`, each at
  /// most `bound` and at least one, with chance `chance`: a character's edges.
  func choiceOr(_ bound: UInt64, likely: [UInt64], chance: Double) -> UInt64 {
    let value: UInt64
    switch origin {
    case .random(var random):
      value =
        random.unit() < chance
        ? likely[Int(random.upTo(UInt64(likely.count - 1)))] : leaning(&random, bound)
      origin = .random(random)
    case .replay, .branches:
      value = replayed(bound)
    }
    return record(value, bound)
  }

  /// Writes `choices` ahead: the flags and choices drawn next are these, each clamped to its
  /// bound, in place of fresh ones, until they run out. So a lean that picks several plain
  /// choices at once, a cluster's characters, draws exactly what the plain path would have drawn
  /// from them, and a replay reads them as it reads any (decision 136).
  func write(_ choices: [UInt64]) {
    written = choices.reversed()
  }

  /// At random, with chance `chance`, which of `count` leans the draw takes, each as likely; nil
  /// on a replay. It records no choice, as a lean is only where the random draw lands: what it
  /// picks it writes as plain choices (decision 136).
  func lean(_ chance: Double, _ count: Int) -> Int? {
    guard case .random(var random) = origin else { return nil }
    let picked = random.unit() < chance ? Int(random.upTo(UInt64(count - 1))) : nil
    origin = .random(random)
    return picked
  }

  /// The next choice written ahead, clamped to `bound`, if any is.
  private func writtenAhead(_ bound: UInt64) -> UInt64? {
    written.popLast().map { value in min(value, bound) }
  }

  /// The next replayed value, clamped to `bound`; 0 once the choices run out. Moves past it.
  private func replayed(_ bound: UInt64) -> UInt64 {
    if case .branches(let tree) = origin { return tree.next(bound) }
    guard case .replay(let choices, let next) = origin, next < choices.count else { return 0 }
    origin = .replay(choices, next: next + 1)
    return min(choices[next].value, bound)
  }

  func record(_ value: UInt64, _ bound: UInt64) -> UInt64 {
    let choice = Choice(value: value, bound: bound)
    drawn.append(choice)
    noted?.add(choice)
    return value
  }
}

/// The bound one time in 16; else uniform up to 3, 255 or the bound, each a third of the rest.
func leaning(_ random: inout SplitMix64, _ bound: UInt64) -> UInt64 {
  let bucket = random.next() % 16
  if bucket == 0 { return bound }
  switch bucket % 3 {
  case 0: return random.upTo(min(3, bound))
  case 1: return random.upTo(min(255, bound))
  default: return random.upTo(bound)
  }
}
