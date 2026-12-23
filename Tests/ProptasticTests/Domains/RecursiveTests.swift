import Testing

@testable import Proptastic

private indirect enum Expr: Hashable {
  case num(Int32)
  case add(Expr, Expr)

  var depth: Int {
    switch self {
    case .num: 0
    case .add(let left, let right): 1 + max(left.depth, right.depth)
    }
  }

  func holds(_ wanted: Int32) -> Bool {
    switch self {
    case .num(let number): number == wanted
    case .add(let left, let right): left.holds(wanted) || right.holds(wanted)
    }
  }
}

private var exprs: Recursive<Expr> {
  recursive(integers(Int32.self).map(Expr.num)) { inner in domain(inner, inner, into: Expr.add) }
}

/// `depth` branches, each in the last, and how deep the last is.
private func nested(_ depth: Int) -> Recursive<Int> {
  recursive(0) { (told: Int, inner) in
    domain { source in told == depth ? told : source.draw(inner(told + 1)) }
  }
}

/// A node of a red-black tree.
private struct Node {
  let red: Bool
  let key: Int32
  let branches: [Node]

  var size: Int { 1 + branches.reduce(0) { size, each in size + each.size } }

  func has(_ wanted: Int32) -> Bool {
    key == wanted || branches.contains { each in each.has(wanted) }
  }

  /// Whether `wanted` is somewhere below a red node.
  func belowRed(_ wanted: Int32) -> Bool {
    branches.contains { each in (red && each.has(wanted)) || each.belowRed(wanted) }
  }

  var keys: [Int32] {
    let before = branches.filter { each in each.key < key }
    let after = branches.filter { each in each.key > key }
    return before.flatMap(\.keys) + [key] + after.flatMap(\.keys)
  }

  var redBelowRed: Bool {
    branches.contains { each in (red && each.red) || each.redBelowRed }
  }
}

/// What a branch is told: its keys, the black nodes on every way down, and whether it may be red.
private struct Told {
  let keys: ClosedRange<Int32>
  let black: Int
  let mayBeRed: Bool
}

/// A red-black tree, or none, up to three black nodes high, as `shrinks.recursive` in the contract
/// says it's drawn.
private var balanced: some Domain<Node?> {
  integers(Int.self).atLeast(0).atMost(3).flatMap { height in
    recursive(Told(keys: -1000...1000, black: height, mayBeRed: false)) { told, inner in
      domain { source in node(source, told, inner) }
    }
  }
}

private func node(
  _ source: Source, _ told: Told, _ inner: (Told) -> Recursive<Node?>
) -> Node? {
  let (low, high) = (told.keys.lowerBound, told.keys.upperBound)
  let room = { (black: Int) in Int32(1 << black) - 1 }
  let fits = low + room(told.black) <= high - room(told.black)
  let red = told.mayBeRed && fits && source.draw(booleans())
  if !red && told.black == 0 { return nil }
  let black = red ? told.black : told.black - 1
  let key = source.draw((low + room(black))...(high - room(black)))
  // No keys left are a range of one, where the height is 0 and none is drawn.
  let below = { (low: Int32, high: Int32) in
    Told(keys: min(low, high)...high, black: black, mayBeRed: !red && low <= high)
  }
  let left = source.draw(inner(below(low, key - 1)))
  let right = source.draw(inner(below(key + 1, high)))
  return Node(red: red, key: key, branches: [left, right].compactMap(\.self))
}

private var asked: some Domain<(tree: Node?, key: Int32)> {
  domain(balanced, integers(Int32.self)) { tree, key in (tree: tree, key: key) }
}

/// A key two levels below the top, under a red node: a tree one level lower has one only if
/// another node turns red, and then holds other keys.
private func isBelowRed(_ asked: (tree: Node?, key: Int32)) -> Bool {
  asked.tree.map { tree in tree.size >= 5 && tree.belowRed(asked.key) } ?? false
}

/// What `start` shrinks to where `fails` says, as a run shrinks it.
private func shrunk<D: Domain>(
  _ domain: D, _ start: [Choice], _ fails: @escaping (D.Value) -> Bool
) async throws -> Shrunk {
  let run = { (source: Source) -> ShrinkTest.Ran in
    let failed = fails(source.draw(domain, in: .draw))
    return failed ? .failed(source.typed) : .passed(source.typed)
  }
  let first = run(.spanned(start))
  #expect(first.failed)
  return await shrunkRelated(
    try #require(first.drawn), seeing: .replaying { source in run(source()) })
}

/// What the first failure of each of 20 seeds shrinks to.
private func fromSeeds<D: Domain>(
  _ domain: D, _ fails: @escaping (D.Value) -> Bool
) async throws -> [D.Value] {
  var ends: [D.Value] = []
  for seed in 0..<UInt64(20) {
    let found = (seed * 100_000..<UInt64.max).lazy.compactMap { seed -> [Choice]? in
      let source = Source.random(seed)
      return fails(source.draw(domain)) ? source.choices.choices : nil
    }
    let ended = try await shrunk(domain, try #require(found.first), fails)
    ends.append(Source.replay(ended.choices.choices).draw(domain))
  }
  return ends
}

/// Values that hold others like them (decision 207).
@Suite struct RecursiveTests {
  @Test func aLeafIsTheSimplestAndABranchHoldsMore() throws {
    #expect(try replayed(exprs, "0/1 0/9").value == .num(0))
    #expect(try replayed(exprs, "1/1 0/1 1/9 0/1 3/9").value == .add(.num(1), .num(2)))
  }

  @Test func everyDepthUpToFourIsDrawnAndNoneBelow() {
    #expect(Set(sampled(exprs, seed: 7, count: 2_000).map(\.depth)) == [0, 1, 2, 3, 4])
  }

  /// Three in four hold others at the top, so of the 4,000 one in four is a leaf.
  @Test func aValueGoesOnLessOftenTheDeeperItIs() {
    let leaves = sampled(exprs, seed: 7, count: 4_000).filter { sum in sum.depth == 0 }
    #expect((900..<1_100).contains(leaves.count))
  }

  @Test func aListOfBranchesStaysSmall() {
    // How many leaves an array of arrays, and so on, has.
    let leaves = recursive(integers(Int32.self).map { _ in 1 }) { inner in
      lists(inner).map { each in each.reduce(0, +) }
    }
    let all = sampled(leaves, seed: 7, count: 1_000).reduce(0, +)
    #expect((5_000..<200_000).contains(all))
  }

  @Test func aLeafWithNoValuesIsRefused() {
    let empty = integers(Int32.self).atLeast(10).atMost(1)
    #expect(refusal(recursive(empty) { inner in inner }) == refusal(empty))
    #expect(refusal(recursive(integers(Int32.self)) { _ in empty }) == refusal(empty))
    #expect(refusal(exprs) == nil)
  }

  @Test func eachBranchIsToldWhatItMayBe() {
    let trees = sampled(balanced, seed: 7, count: 500).compactMap(\.self)
    for tree in trees {
      #expect(zip(tree.keys, tree.keys.dropFirst()).allSatisfy(<), "\(tree)")
      #expect(!tree.redBelowRed, "\(tree)")
    }
    #expect(trees.contains { tree in tree.size > 7 })
  }

  /// As deep as a branch may go, on a test's own thread.
  @Test func aRuleMayGo99BranchesDeep() throws {
    #expect(try replayed(nested(99), "").value == 99)
  }

  @Test func aRuleThatGoes100BranchesDeepIsRefused() throws {
    try refuse(tooDeep: 99, told: 1)
    let refused = #expect(throws: TooDeep.self) { try refuse(tooDeep: 100, told: 1) }
    #expect(
      refused?.debugDescription == """
        proptastic: recursive() went 100 branches deep, and was told 1 there: draw a value with \
        no branches once what it's told runs out
        """)
  }

  #if os(macOS) || os(Linux)
    @Test func theRefusalEndsTheProcess() async throws {
      #expect(try replayed(nested(99), "").value == 99)
      let ended = await #expect(
        processExitsWith: .failure, observing: [\.standardErrorContent]
      ) {
        _ = try replayed(nested(100), "")
      }
      let said = String(bytes: try #require(ended).standardErrorContent, encoding: .utf8)
      #expect(
        try #require(said).contains(
          "proptastic: recursive() went 100 branches deep, and was told 100"))
    }
  #endif

  @Test func aSumShrinksToTheBranchThatFails() async throws {
    let ends = try await fromSeeds(exprs) { sum in sum.holds(7) }
    #expect(Set(ends) == [.num(7)])
  }

  @Test func aBalancedTreeShrinksToTheLowestThatFails() async throws {
    let ends = try await fromSeeds(asked, isBelowRed)
    #expect(Set(ends.map { ended in ended.tree?.size }) == [5])
  }

  /// The contract's own shrinks of the same failure, which every edition's test holds to.
  @Test func aShrinkIsEveryEditionsShrink() async throws {
    let shrinks = try contractSection("shrinks", "recursive", "shrinks")
    #expect(!shrinks.isEmpty)
    for each in shrinks {
      let start = try Choices(parsing: try #require(each["from"] as? String)).choices
      let ended = try await shrunk(asked, start, isBelowRed)
      #expect(Choices(ended.choices.choices).text == each["found"] as? String)
      #expect(ended.runs == each["runs"] as? Int)
      #expect(ended.steps == each["steps"] as? Int)
    }
  }
}
