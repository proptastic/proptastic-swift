import Testing

/// One label of an input's tree.
enum InputLabel: Equatable {
  case input
  case node
  case empty
  case colour(TreeColour)
  case number(Int32)
  /// A term's or a type's constructor.
  case word(String)
}

/// What has a tree of labels to compare.
protocol TreeLabelled {
  /// Adds its labels to `all`.
  func label(_ all: inout LabelTree)
}

/// A labelled tree as its labels, children before parents, and for each the place of the first
/// leaf under it.
struct LabelTree {
  private(set) var labels: [InputLabel] = []
  private(set) var firstLeaf: [Int] = []

  init(_ input: some TreeLabelled) {
    input.label(&self)
  }

  /// Adds `label`, over what `parts` adds.
  mutating func parent(_ label: InputLabel, _ parts: (inout LabelTree) -> Void) {
    let from = labels.count
    parts(&self)
    labels.append(label)
    firstLeaf.append(from)
  }

  mutating func leaf(_ label: InputLabel) {
    parent(label) { _ in }
  }

  /// Adds the constructor `word`, over `parts`.
  mutating func word(_ word: String, _ parts: any TreeLabelled...) {
    parent(.word(word)) { all in
      for part in parts { part.label(&all) }
    }
  }

  /// The places whose subtree starts at a leaf no later place's does: the only ones whose
  /// distances have to be worked out from nothing.
  var keyRoots: [Int] {
    labels.indices.filter { at in !firstLeaf[(at + 1)...].contains(firstLeaf[at]) }
  }
}

extension Int32: TreeLabelled {
  func label(_ all: inout LabelTree) {
    all.leaf(.number(self))
  }
}

/// How far apart two inputs are: the fewest labels to change, add or take out to turn one's tree
/// into the other's (Zhang and Shasha's tree edit distance, 1989), each edit costing 1.
struct TreeDistance {
  private let one: LabelTree
  private let other: LabelTree
  /// The distance between the subtree at each place of one and the one at each of the other.
  private var trees: [[Int]]

  static func between<Input: TreeLabelled>(_ one: Input, _ other: Input) -> Int {
    var distance = TreeDistance(one: LabelTree(one), other: LabelTree(other))
    for root in distance.one.keyRoots {
      for otherRoot in distance.other.keyRoots { distance.compareForests(root, otherRoot) }
    }
    return distance.trees.last?.last ?? 0
  }

  private init(one: LabelTree, other: LabelTree) {
    self.one = one
    self.other = other
    let row = Array(repeating: 0, count: other.labels.count)
    trees = Array(repeating: row, count: one.labels.count)
  }

  /// Fills in `trees` for each pair of subtrees that start where those at `root` and `otherRoot`
  /// do.
  private mutating func compareForests(_ root: Int, _ otherRoot: Int) {
    let (from, otherFrom) = (one.firstLeaf[root], other.firstLeaf[otherRoot])
    let columns = otherRoot - otherFrom + 2
    // The distance between the first `row` places of one and the first `column` of the other.
    var forest = [Array(0..<columns)]
    for row in 1..<(root - from + 2) {
      forest.append([row] + Array(repeating: 0, count: columns - 1))
      for column in 1..<columns {
        let (at, to) = (from + row - 1, otherFrom + column - 1)
        let (rest, otherRest) = (one.firstLeaf[at] - from, other.firstLeaf[to] - otherFrom)
        let whole = rest == 0 && otherRest == 0
        let kept =
          whole
          ? forest[row - 1][column - 1] + (one.labels[at] == other.labels[to] ? 0 : 1)
          : forest[rest][otherRest] + trees[at][to]
        let least = min(kept, forest[row - 1][column] + 1, forest[row][column - 1] + 1)
        forest[row][column] = least
        if whole { trees[at][to] = least }
      }
    }
  }
}

@Suite struct TreeDistanceTests {
  private func apart(_ one: String, _ other: String) throws -> Int {
    TreeDistance.between(try TreeInput(reading: one), try TreeInput(reading: other))
  }

  @Test func distancesCountTheLabelsThatChange() throws {
    #expect(try apart("((T (E) 0 0 (E)),1)", "((T (E) 0 0 (E)),1)") == 0)
    #expect(try apart("((T (E) 0 0 (E)),1)", "((T (E) 0 0 (E)),2)") == 1)
    // The empty tree's label becomes the node's, and four more are added.
    #expect(try apart("((E),1)", "((T (E) 0 0 (E)),1)") == 4)
    // A node taken out from between two others leaves the one below in its place.
    let chain = "((T (E) 0 0 (T (E) 1 0 (T (E) 2 0 (E)))),0)"
    #expect(try apart(chain, "((T (E) 0 0 (T (E) 2 0 (E))),0)") == 4)
    // Mirror images are apart, though they're one size: one node goes and another comes.
    let left = "((T (T (E) 0 0 (E)) 1 0 (E)),0)"
    #expect(try apart(left, "((T (E) 0 0 (T (E) 1 0 (E))),0)") == 2)
    let black = "((T (B) (E) 0 0 (E)),0)"
    #expect(try apart(black, "((T (R) (E) 0 0 (E)),0)") == 1)
  }
}
