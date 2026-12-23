/// A try's choices as the tree its branches make: what each branch drew itself, and the branches
/// inside it, as Java's `Branches` keeps them (decision 207). In a flat sequence a tree's height,
/// one lower, moves every later choice to another draw; here each branch keeps its own, so the
/// tree can change shape and stay the tree it was.
struct Branches: Hashable, Sendable {
  /// What one branch drew, or what no branch did.
  struct Part: Hashable, Sendable {
    /// The choices drawn outside the branches in it.
    var own: [Choice] = []
    /// The parts drawn straight inside it, in order.
    var inner: [Int] = []
  }

  /// Where `parts` has what no branch drew.
  static let top = 0

  /// What's drawn outside any branch, then each branch, in the order they opened.
  private(set) var parts: [Part]

  /// The branches of `drawn`, by its spans; nil where it drew no recursive value.
  init?(_ drawn: Typed) {
    let spans = drawn.spans
    let branches = (0..<spans.count).filter { span in spans.label(span) == .branch }
    if branches.isEmpty { return nil }
    var parts = Array(repeating: Part(), count: branches.count + 1)
    var holder = Array(repeating: Self.top, count: drawn.choices.count)
    var partOf: [Int: Int] = [:]
    for (place, span) in branches.enumerated() {
      let part = place + 1
      partOf[span] = part
      let around = sequence(first: span) { inner in spans.parent(inner) }.dropFirst()
      parts[around.lazy.compactMap { outer in partOf[outer] }.first ?? Self.top].inner.append(part)
      // A branch opens after the one it's in, so the innermost is written last.
      for at in spans.from(span)..<spans.to(span) { holder[at] = part }
    }
    for (part, choice) in zip(holder, drawn.choices) { parts[part].own.append(choice) }
    self.parts = parts
  }

  /// The part `part` is straight inside; `top` for a branch in no other.
  func outer(_ part: Int) -> Int {
    parts.firstIndex { each in each.inner.contains(part) } ?? Self.top
  }

  /// Every branch inside `part`, at any depth, each before those in it.
  func inside(_ part: Int) -> [Int] {
    parts[part].inner.flatMap { each in [each] + inside(each) }
  }

  /// These, with `part`'s own choice at `at` made `value`.
  func with(_ part: Int, _ at: Int, _ value: UInt64) -> Branches {
    var changed = self
    changed.parts[part].own[at].value = value
    return changed
  }

  /// These, with the branch `inner` where the branch `outer` was.
  func replaced(_ outer: Int, by inner: Int) -> Branches {
    var changed = self
    for part in parts.indices {
      changed.parts[part].inner = parts[part].inner.map { each in each == outer ? inner : each }
    }
    return changed
  }

  /// Where `part`'s own choices have a number, one with more than two values: the rest are flags,
  /// or an edge's.
  func numbers(_ part: Int) -> [Int] {
    let own = parts[part].own
    return own.indices.filter { at in !isFlag(own[at].bound) }
  }
}

private func isFlag(_ bound: UInt64) -> Bool { bound <= 1 }

/// `Branches` read back as a source's draws ask: a branch the replay opens reads the next branch
/// inside the one it was in, and a draw the next choice there of its kind, a flag or a number. What
/// there's none left of is 0, a value's simplest.
final class BranchReplay {
  /// A branch open now: its span, its part, nil where the tree had no such branch, and how far
  /// it's read.
  private struct Open {
    let span: Int?
    let part: Branches.Part?
    var at = 0
    var branch = 0
  }

  private let tree: Branches
  private var open: [Open]

  init(_ tree: Branches) {
    self.tree = tree
    open = [Open(span: nil, part: tree.parts[Branches.top])]
  }

  /// A branch opened, its span `span`.
  func opened(_ span: Int) {
    let within = open[open.count - 1]
    open[open.count - 1].branch += 1
    let inner = within.part?.inner.dropFirst(within.branch).first
    open.append(Open(span: span, part: inner.map { part in tree.parts[part] }))
  }

  /// The branches whose spans have `ended`, closed.
  func closed(_ ended: (Int) -> Bool) {
    while let span = open.last?.span, ended(span) { open.removeLast() }
  }

  /// The next choice of a draw up to `bound`.
  func next(_ bound: UInt64) -> UInt64 {
    let now = open[open.count - 1]
    let own = now.part?.own ?? []
    let ofItsKind = { (at: Int) in isFlag(own[at].bound) == isFlag(bound) }
    guard let at = (now.at..<max(now.at, own.count)).first(where: ofItsKind) else { return 0 }
    open[open.count - 1].at = at + 1
    return min(own[at].value, bound)
  }

  /// The next limbs of a wide draw up to `bound`, each asked for up to its own bound: `bound`'s
  /// limb there while every one before it is `bound`'s, else any.
  func limbs(_ bound: [UInt64]) -> [UInt64] {
    var onBound = true
    return bound.map { most in
      let limb = next(onBound ? most : .max)
      onBound = onBound && limb == most
      return limb
    }
  }
}
