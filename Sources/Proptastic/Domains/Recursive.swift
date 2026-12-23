/// How likely a value goes on past a leaf, at each level, the top first: less the deeper it is, so
/// a list of branches has tens of leaves, not thousands. Past the last, there are only leaves.
private let goesOn = [0.75, 0.5, 0.25, 0.125]

/// How many branches deep a rule that never ends is stopped, with a message, rather than by the
/// stack.
private let deepestBranch = 100

/// A value that may hold others like it, as JSON, folders and expressions do: one from `leaf`, or
/// one from the domain `inner` makes out of the branches it's handed. It shrinks toward a leaf, and
/// a branch toward one inside it. At most four branches are nested, so every draw ends.
///
/// `inner` is called as the domain is made, not for each value drawn.
///
/// ```swift
/// indirect enum Expr {
///   case num(Int)
///   case add(Expr, Expr)
/// }
///
/// let numbers = integers(Int.self).map(Expr.num)
/// let exprs = recursive(numbers) { inner in domain(inner, inner, into: Expr.add) }
/// await forAll(exprs).check { expr in #expect(!"\(expr)".isEmpty) }
/// ```
public func recursive<Leaf: IntoDomain, Inner: IntoDomain<Leaf.Value>>(
  _ leaf: Leaf, _ inner: (Recursive<Leaf.Value>) -> Inner
) -> Recursive<Leaf.Value> {
  let leaf = leaf.asDomain
  var level = Recursive(refusal: refusal(of: leaf)) { source in source.draw(leaf) }
  for chance in goesOn.reversed() {
    let goesOn = inner(level).asDomain
    level = Recursive(refusal: level.refusal ?? refusal(of: goesOn)) { source in
      source.flag(chance) ? source.draw(goesOn) : source.draw(leaf)
    }
  }
  return level
}

/// A value whose branches are each told what they may be: how high a balanced tree still is, or
/// which keys are left. `branch` makes the domain for what it's told, `top` first, and draws each
/// branch inside from `inner(next)`. What it's told has to end it, as a height of 0 does: 100
/// branches deep it traps, saying so.
///
/// ```swift
/// struct Tree {
///   let height: Int
///   let branches: [Tree]
/// }
///
/// let trees = recursive(3) { height, inner in
///   domain { source in
///     let below = height == 0 ? 0 : 2
///     return Tree(
///       height: height, branches: (0..<below).map { _ in source.draw(inner(height - 1)) })
///   }
/// }
/// await forAll(trees).check { tree in
///   #expect(tree.branches.allSatisfy { each in each.height == tree.height - 1 })
/// }
/// ```
public func recursive<Told, Branch: IntoDomain>(
  _ top: Told, _ branch: @escaping (Told, @escaping (Told) -> Recursive<Branch.Value>) -> Branch
) -> Recursive<Branch.Value> {
  told(top, depth: 0, branch)
}

/// The branch told `now`, `depth` branches inside the top.
private func told<Told, Branch: IntoDomain>(
  _ now: Told, depth: Int,
  _ branch: @escaping (Told, @escaping (Told) -> Recursive<Branch.Value>) -> Branch
) -> Recursive<Branch.Value> {
  // Traps: a draw has to give a value, and there's none to give.
  // swift-format-ignore: NeverUseForceTry
  try! refuse(tooDeep: depth, told: now)  // swiftlint:disable:this force_try
  return Recursive { source in
    source.draw(branch(now) { next in told(next, depth: depth + 1, branch) })
  }
}

/// Throws where a branch told `now` is too deep, `depth` branches inside the top, saying so.
func refuse<Told>(tooDeep depth: Int, told now: Told) throws(TooDeep) {
  if depth < deepestBranch { return }
  throw TooDeep(
    debugDescription: "proptastic: recursive() went \(deepestBranch) branches deep, and was told "
      + "\(now) there: draw a value with no branches once what it's told runs out")
}

/// A rule for `recursive` that never ends, with what the trap says.
struct TooDeep: Error, Equatable, CustomDebugStringConvertible {
  let debugDescription: String
}

/// A value that may hold others like it, or a branch of one: made by `recursive(…)`, which hands
/// one to your closure for its branches.
public struct Recursive<Value>: Domain, Refusing {
  let refusal: String?
  let body: (Source) -> Value

  init(refusal: String? = nil, _ body: @escaping (Source) -> Value) {
    self.refusal = refusal
    self.body = body
  }

  /// A leaf or a value of its branches, in a span of its own, so the shrinker can change the shape
  /// and keep the branches.
  public func draw(_ source: Source) -> Value {
    let span = source.open(.branch)
    defer { source.close(span) }
    return body(source)
  }
}
