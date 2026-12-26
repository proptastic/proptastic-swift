/// A delete that a bug left a tree with a shape rebalancing has no case for.
struct NoCase: Error {}

extension KeyedTree {
  /// Its top where that's of `colour`.
  fileprivate func top(_ colour: TreeColour) -> KeyedNode? {
    guard let top, top.colour == colour else { return nil }
    return top
  }

  fileprivate func isTop(_ colour: TreeColour) -> Bool { top(colour) != nil }

  fileprivate func painted(_ colour: TreeColour) -> KeyedTree {
    guard let top else { return .empty }
    return .coloured(colour, top.left, top.entry, top.right)
  }

  fileprivate static func red(
    _ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree
  ) -> KeyedTree {
    .coloured(.red, left, entry, right)
  }

  fileprivate static func black(
    _ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree
  ) -> KeyedTree {
    .coloured(.black, left, entry, right)
  }

  /// Whether this is a red-black tree: in order, its top black, no red node under a red one, and
  /// as many black nodes on every way down.
  var isBalanced: Bool { !isTop(.red) && isInOrder && height != nil }

  /// How many black nodes are on each way down, if as many are on all, and no red node is under a
  /// red one.
  var height: Int? {
    guard let top else { return 0 }
    guard let left = top.left.height, left == top.right.height else { return nil }
    guard top.colour == .red else { return left + 1 }
    return top.left.isTop(.red) || top.right.isTop(.red) ? nil : left
  }
}

/// Red-black trees: Okasaki's insert, and the delete Kahrs gave it, each written from its
/// description, with a bug planted in one place at a time. The bugs are the paper's by name; what
/// each does is worked out from its name and the answers the paper prints.
struct RedBlackTrees {
  let bug: String

  func insert(_ entry: KeyedEntry, _ tree: KeyedTree) -> KeyedTree {
    if bug == "insert_1" { return .black(.empty, entry, .empty) }
    return grown(entry, tree).painted(.black)
  }

  /// `tree` with `entry` in it, its top perhaps red over a red node.
  private func grown(_ entry: KeyedEntry, _ tree: KeyedTree) -> KeyedTree {
    guard let top = tree.top else {
      return .coloured(bug == "miscolor_insert" ? .black : .red, .empty, entry, .empty)
    }
    switch KeySide(of: entry.key, from: top.key) {
    case .below: return grownBelow(entry, top)
    case .above: return grownAbove(entry, top)
    case .same:
      return bug == "insert_3" ? tree : .coloured(top.colour, top.left, entry, top.right)
    }
  }

  private func grownBelow(_ entry: KeyedEntry, _ top: KeyedNode) -> KeyedTree {
    let left = grown(entry, top.left)
    if top.colour == .red { return .red(left, top.entry, top.right) }
    if bug == "no_balance_insert_1" { return .black(left, top.entry, top.right) }
    return balance(left, top.entry, top.right)
  }

  private func grownAbove(_ entry: KeyedEntry, _ top: KeyedNode) -> KeyedTree {
    if bug == "insert_2" {
      return .coloured(top.colour, top.left, KeyedEntry(top.key, entry.value), top.right)
    }
    if top.colour == .red { return .red(top.left, top.entry, grown(entry, top.right)) }
    // The printed answer needs more than no rebalancing: the branch's top is black too, as when
    // the whole insert goes on there, not its inner step.
    if bug == "no_balance_insert_2" {
      return .black(top.left, top.entry, insert(entry, top.right))
    }
    return balance(top.left, top.entry, grown(entry, top.right))
  }

  /// A black node over `left` and `right`, or, where one of them is a red node over a red one, the
  /// three nodes as a red one over two black.
  private func balance(
    _ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree
  ) -> KeyedTree {
    if let top = left.top(.red) {
      if let below = top.left.top(.red) { return balancedOuter(top, below, (entry, right)) }
      if let below = top.right.top(.red) {
        let first = KeyedTree.black(top.left, top.entry, below.left)
        return .red(first, below.entry, .black(below.right, entry, right))
      }
    }
    if let top = right.top(.red) {
      if let below = top.left.top(.red) {
        let last = KeyedTree.black(below.right, top.entry, top.right)
        return .red(.black(left, entry, below.left), below.entry, last)
      }
      if let below = top.right.top(.red) {
        return .red(.black(left, entry, top.left), top.entry, below.blackened)
      }
    }
    return .black(left, entry, right)
  }

  /// `balance`'s first case, `below` left of `top` left of the node over `last`: the swaps are
  /// planted here.
  private func balancedOuter(
    _ top: KeyedNode, _ below: KeyedNode, _ last: (entry: KeyedEntry, right: KeyedTree)
  ) -> KeyedTree {
    var (second, third, fourth) = (below.right, top.right, last.right)
    if bug == "swap_bc" { swap(&second, &third) }
    if bug == "swap_cd" { swap(&third, &fourth) }
    let first = KeyedTree.black(below.left, below.entry, second)
    return .red(first, top.entry, .black(third, last.entry, fourth))
  }
}

extension KeyedNode {
  fileprivate var blackened: KeyedTree { .black(left, entry, right) }
}

extension RedBlackTrees {
  /// `tree` without `key`; throws where a bug left it a shape rebalancing has no case for.
  func delete(_ key: Int32, _ tree: KeyedTree) throws(NoCase) -> KeyedTree {
    try without(key, tree).painted(bug == "miscolor_delete" ? .red : .black)
  }

  /// `tree` without `key`, one black node less deep where its top was black.
  private func without(_ key: Int32, _ tree: KeyedTree) throws(NoCase) -> KeyedTree {
    guard let top = tree.top else { return .empty }
    let side = KeySide(of: key, from: top.key)
    if side == .same { return try join(top.left, top.right) }
    let isLeft = (bug == "delete_5" ? side.mirrored : side) == .below
    let shrunk = try without(key, isLeft ? top.left : top.right)
    if bug == "delete_4" { return shrunk }
    if isLeft {
      return top.left.isTop(.black)
        ? try balanceLeft(shrunk, top.entry, top.right) : .red(shrunk, top.entry, top.right)
    }
    return top.right.isTop(.black)
      ? try balanceRight(top.left, top.entry, shrunk) : .red(top.left, top.entry, shrunk)
  }

  /// `left`, one black node short, and `right` under one node.
  private func balanceLeft(
    _ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree
  ) throws(NoCase) -> KeyedTree {
    if left.isTop(.red) { return .red(left.painted(.black), entry, right) }
    if right.isTop(.black) { return balance(left, entry, right.painted(.red)) }
    guard let far = right.top(.red), let near = far.left.top(.black), far.right.isTop(.black)
    else { throw NoCase() }
    // Painted red, `far`'s right branch gives up the black node its left one lost.
    let last = far.right.painted(bug == "miscolor_balLeft" ? .black : .red)
    let rest = balance(near.right, far.entry, last)
    return .red(.black(left, entry, near.left), near.entry, rest)
  }

  /// `left` and `right`, one black node short, under one node: `balanceLeft`'s mirror image.
  private func balanceRight(
    _ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree
  ) throws(NoCase) -> KeyedTree {
    if right.isTop(.red) { return .red(left, entry, right.painted(.black)) }
    if left.isTop(.black) { return balance(left.painted(.red), entry, right) }
    guard let far = left.top(.red), let near = far.right.top(.black), far.left.isTop(.black)
    else { throw NoCase() }
    let first = far.left.painted(bug == "miscolor_balRight" ? .black : .red)
    let rest = balance(first, far.entry, near.left)
    return .red(rest, near.entry, .black(near.right, entry, right))
  }

  /// Two trees as deep as each other as one, every key of the first below the second's.
  private func join(_ left: KeyedTree, _ right: KeyedTree) throws(NoCase) -> KeyedTree {
    guard let one = left.top else { return right }
    guard let other = right.top else { return left }
    switch (one.colour == .red, other.colour == .red) {
    case (false, true): return .red(try join(left, other.left), other.entry, other.right)
    case (true, false): return .red(one.left, one.entry, try join(one.right, right))
    case (true, true):
      let middle = try join(one.right, other.left)
      let colour: TreeColour = bug == "miscolor_join_1" ? .black : .red
      return split(middle, one, other, colour)
        ?? .red(one.left, one.entry, .red(middle, other.entry, other.right))
    case (false, false):
      let middle = try join(one.right, other.left)
      let colour: TreeColour = bug == "miscolor_join_2" ? .red : .black
      if let split = split(middle, one, other, colour) { return split }
      return try balanceLeft(one.left, one.entry, .black(middle, other.entry, other.right))
    }
  }

  /// `middle`'s top, where it's red, over the two nodes painted `colour`, each with a branch of it.
  private func split(
    _ middle: KeyedTree, _ one: KeyedNode, _ other: KeyedNode, _ colour: TreeColour
  ) -> KeyedTree? {
    middle.top(.red).map { top in
      .red(
        .coloured(colour, one.left, one.entry, top.left), top.entry,
        .coloured(colour, top.right, other.entry, other.right))
    }
  }
}
