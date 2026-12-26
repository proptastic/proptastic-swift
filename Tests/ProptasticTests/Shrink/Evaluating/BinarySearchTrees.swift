/// Binary search trees, and the eight bugs of "How to Specify It!", each as its prose says but for
/// `insert_2`: see `insert`.
enum BinarySearchTrees {
  /// `tree` with `entry` in it.
  ///
  /// The prose's second bug inserts a duplicate, which would also break the trees' order. The
  /// paper has no task where `insert_2` does, and its answers fail only where a key above a node's
  /// is taken for the node's own, so that is the bug here.
  static func insert(_ bug: String, _ entry: KeyedEntry, _ tree: KeyedTree) -> KeyedTree {
    let alone = KeyedTree.node(.empty, entry, .empty)
    guard let top = tree.top, bug != "insert_1" else { return alone }
    switch KeySide(of: entry.key, from: top.key) {
    case .below: return .node(insert(bug, entry, top.left), top.entry, top.right)
    case .above where bug != "insert_2":
      return .node(top.left, top.entry, insert(bug, entry, top.right))
    case .same where bug == "insert_3": return tree
    default: return .node(top.left, KeyedEntry(top.key, entry.value), top.right)
    }
  }

  static func delete(_ bug: String, _ key: Int32, _ tree: KeyedTree) -> KeyedTree {
    guard let top = tree.top else { return .empty }
    let side = KeySide(of: key, from: top.key)
    if side == .same { return join(top.left, top.right) }
    let isLeft = (bug == "delete_5" ? side.mirrored : side) == .below
    let rest = delete(bug, key, isLeft ? top.left : top.right)
    if bug == "delete_4" { return rest }
    return isLeft ? .node(rest, top.entry, top.right) : .node(top.left, top.entry, rest)
  }

  /// Two trees as one, every key of the first below the second's.
  private static func join(_ left: KeyedTree, _ right: KeyedTree) -> KeyedTree {
    guard let one = left.top else { return right }
    guard let other = right.top else { return left }
    let middle = join(one.right, other.left)
    return .node(one.left, one.entry, .node(middle, other.entry, other.right))
  }

  /// Both trees' entries, the first's value where both have a key.
  static func union(_ bug: String, _ one: KeyedTree, _ other: KeyedTree) -> KeyedTree {
    guard let top = one.top else { return other }
    guard let otherTop = other.top else { return one }
    let side = KeySide(of: top.key, from: otherTop.key)
    switch bug {
    case "union_6": return firstOnTop(bug, top, otherTop)
    case "union_7" where side == .below: return firstOnTop(bug, top, otherTop)
    case "union_8" where side == .below: return firstSplitting(bug, top, otherTop)
    case "union_7" where side == .above: return union(bug, other, one)
    case "union_8" where side == .above: return union(bug, other, one)
    default:
      let left = union(bug, top.left, part(of: other, .below, top.key))
      return .node(left, top.entry, union(bug, top.right, part(of: other, .above, top.key)))
    }
  }

  /// The first tree's top over the second's, everything left of the second's top between them.
  private static func firstOnTop(
    _ bug: String, _ one: KeyedNode, _ other: KeyedNode
  ) -> KeyedTree {
    let between = union(bug, one.right, other.left)
    return .node(one.left, one.entry, .node(between, other.entry, other.right))
  }

  /// The first tree's top over both, only the second's left branch split by its key.
  private static func firstSplitting(
    _ bug: String, _ one: KeyedNode, _ other: KeyedNode
  ) -> KeyedTree {
    let above = KeyedTree.node(
      part(of: other.left, .above, one.key), other.entry, other.right)
    let left = union(bug, one.left, part(of: other.left, .below, one.key))
    return .node(left, one.entry, union(bug, one.right, above))
  }

  /// The part of `tree` on one `side` of `key`.
  private static func part(of tree: KeyedTree, _ side: KeySide, _ key: Int32) -> KeyedTree {
    guard let top = tree.top else { return .empty }
    let (left, right) = (part(of: top.left, side, key), part(of: top.right, side, key))
    switch KeySide(of: top.key, from: key) {
    case side: return .node(left, top.entry, right)
    case .below: return right
    case .above: return left
    case .same: return side == .below ? left : right
    }
  }
}
