@testable import Proptastic

/// How a property's trees are drawn.
enum TreeWay: String, CaseIterable {
  /// Any tree, by its type: the property's precondition rejects one that isn't valid.
  case any = "Any"
  /// Valid trees only, each key within the ones above it.
  case valid = "Valid"
  /// Whatever a list of inserts makes of an empty tree.
  case built = "Built"
}

/// A search tree's type as a person has it, drawn by hand as `@Arbitrary` would draw it.
private indirect enum AnySearchTree: Arbitrary {
  case empty
  case node(AnySearchTree, Int32, Int32, AnySearchTree)

  var tree: KeyedTree {
    guard case .node(let left, let key, let value, let right) = self else { return .empty }
    return .node(left.tree, KeyedEntry(key, value), right.tree)
  }

  static func arbitrary(from source: Source, byType: ByType) -> AnySearchTree {
    byType.oneOf(
      AnySearchTree.self, from: source,
      [
        Variant(holds: { _ in }, draw: { _, _ in .empty }),
        Variant(
          holds: { parts in holds(&parts) },
          draw: { source, byType in
            .node(
              byType.draw(AnySearchTree.self, from: source),
              byType.draw(Int32.self, from: source), byType.draw(Int32.self, from: source),
              byType.draw(AnySearchTree.self, from: source))
          }),
      ])
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(AnySearchTree.self)
    parts.holds(Int32.self)
  }
}

extension TreeColour: Arbitrary {
  static func arbitrary(from source: Source, byType: ByType) -> TreeColour {
    byType.oneOf(
      TreeColour.self, from: source,
      [
        Variant(holds: { _ in }, draw: { _, _ in .red }),
        Variant(holds: { _ in }, draw: { _, _ in .black }),
      ])
  }
}

/// A red-black tree's type as a person has it, drawn by hand as `@Arbitrary` would draw it.
private indirect enum AnyRedBlackTree: Arbitrary {
  case empty
  case node(TreeColour, AnyRedBlackTree, Int32, Int32, AnyRedBlackTree)

  var tree: KeyedTree {
    guard case .node(let colour, let left, let key, let value, let right) = self else {
      return .empty
    }
    return .coloured(colour, left.tree, KeyedEntry(key, value), right.tree)
  }

  static func arbitrary(from source: Source, byType: ByType) -> AnyRedBlackTree {
    byType.oneOf(
      AnyRedBlackTree.self, from: source,
      [
        Variant(holds: { _ in }, draw: { _, _ in .empty }),
        Variant(
          holds: { parts in holds(&parts) },
          draw: { source, byType in
            .node(
              byType.draw(TreeColour.self, from: source),
              byType.draw(AnyRedBlackTree.self, from: source),
              byType.draw(Int32.self, from: source), byType.draw(Int32.self, from: source),
              byType.draw(AnyRedBlackTree.self, from: source))
          }),
      ])
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(TreeColour.self)
    parts.holds(AnyRedBlackTree.self)
    parts.holds(Int32.self)
  }
}

/// The least and the most a key may be; the first past the second where none is left.
private struct KeyRoom {
  let low: Int64
  let high: Int64

  static let all = KeyRoom(low: Int64(Int32.min), high: Int64(Int32.max))

  var isEmpty: Bool { low > high }

  var keys: Integers<Int32> {
    integers(Int32.self).atLeast(Int32(low)).atMost(Int32(high))
  }

  func below(_ key: Int32) -> KeyRoom { KeyRoom(low: low, high: Int64(key) - 1) }

  func above(_ key: Int32) -> KeyRoom { KeyRoom(low: Int64(key) + 1, high: high) }

  /// The room for the key over two branches with `height` black nodes on each way down, which
  /// hold at least `2^height - 1` keys each.
  func middle(_ height: Int) -> KeyRoom {
    let least = Int64(1 << height) - 1
    return KeyRoom(low: low + least, high: high - least)
  }
}

/// How many levels a valid search tree is drawn down to.
private let treeLevels = 5

/// How likely a valid search tree goes on at each branch: some 8 nodes in all.
private let treeGrows = 0.7

/// A search tree, each branch told the room for its keys and how many levels are left.
private func validSearchTrees() -> Recursive<KeyedTree> {
  // Made once, as a tree draws a value for each node.
  let values = integers(Int32.self)
  return recursive((room: KeyRoom.all, levels: treeLevels)) { told, inner in
    domain { source in
      let (room, levels) = told
      if room.isEmpty || levels == 0 || !source.flag(treeGrows) { return KeyedTree.empty }
      let key = source.draw(room.keys)
      let entry = KeyedEntry(key, source.draw(values))
      let left = source.draw(inner((room.below(key), levels - 1)))
      return .node(left, entry, source.draw(inner((room.above(key), levels - 1))))
    }
  }
}

/// The most black nodes on a way down a valid red-black tree.
private let tallest = 3

extension TreeForm {
  /// What the branches are to be under a red top, or a black one.
  fileprivate func below(red: Bool) -> TreeForm {
    red
      ? TreeForm(height: height, mayBeRed: false) : TreeForm(height: height - 1, mayBeRed: true)
  }

  /// Whether the top may be red in `room`, which it is only where a red one fits.
  fileprivate func mayBeRed(in room: KeyRoom) -> Bool {
    mayBeRed && !room.middle(height).isEmpty
  }
}

/// A red-black tree of `form`, each branch told the room for its keys and its own form.
private func validRedBlackTrees(_ height: Int) -> Recursive<KeyedTree> {
  // Made once, as a tree draws a value for each node.
  let values = integers(Int32.self)
  let top = (room: KeyRoom.all, form: TreeForm(height: height, mayBeRed: false))
  return recursive(top) { told, inner in
    domain { source in
      let (room, form) = told
      let isRed = form.mayBeRed(in: room) && source.flag(0.5)
      if !isRed && form.height == 0 { return KeyedTree.empty }
      let below = form.below(red: isRed)
      let key = source.draw(room.middle(below.height).keys)
      let entry = KeyedEntry(key, source.draw(values))
      let left = source.draw(inner((room.below(key), below)))
      let right = source.draw(inner((room.above(key), below)))
      return .coloured(isRed ? .red : .black, left, entry, right)
    }
  }
}

/// A program's trees drawn one of three ways, each as a person would write it with proptastic's
/// own domains, and the choices that draw a given tree, to tell whether shrinking could have
/// reached it.
struct TreeDraws {
  let program: TreeProgram
  let way: TreeWay

  private var trees: Made<KeyedTree> {
    switch way {
    case .any where program.isColoured:
      return domain { source in source.draw(any(AnyRedBlackTree.self).map(\.tree)) }
    case .any: return domain { source in source.draw(any(AnySearchTree.self).map(\.tree)) }
    case .valid where program.isColoured:
      return domain { source in
        let height = source.draw(integers(UInt32.self).atMost(UInt32(tallest)))
        return source.draw(validRedBlackTrees(Int(height)))
      }
    case .valid: return domain { source in source.draw(validSearchTrees()) }
    case .built:
      let numbers = integers(Int32.self)
      let entry = domain(numbers, numbers, into: KeyedEntry.init)
      return domain { source in built(source.draw(lists(entry))) }
    }
  }

  /// The entries put into an empty tree one by one, by the insert with no bug.
  private func built(_ entries: [KeyedEntry]) -> KeyedTree {
    entries.reduce(.empty) { tree, entry in program.insert("", entry, tree) }
  }

  /// What `property` is given: a tree alone, or, as `domain(trees, integers(), into:)` draws
  /// them, a record of its trees and its numbers.
  func inputs(_ property: TreeProperty) -> Made<TreeInput> {
    let (trees, numbers) = (trees, integers(Int32.self))
    if property.trees + property.numbers == 1 {
      return domain { source in TreeInput(trees: [source.draw(trees)]) }
    }
    return domain { source in
      let record = source.open(.record)
      defer { source.close(record) }
      return TreeInput(
        trees: (0..<property.trees).map { _ in source.draw(trees, in: .field) },
        numbers: (0..<property.numbers).map { _ in source.draw(numbers, in: .field) })
    }
  }
}

/// `number`'s choice in `domain`, which has to hold it.
private func spelled(_ number: Int32, in domain: Integers<Int32> = integers(Int32.self)) -> UInt64 {
  guard let choice = domain.plainChoices(of: number)?.first else {
    preconditionFailure("\(number) isn't in \(domain.written.said)")
  }
  return choice
}

extension TreeDraws {
  /// The simplest choices that draw `input`, if any do.
  func choices(_ property: TreeProperty, of input: TreeInput) -> [Choice]? {
    let inputs = inputs(property)
    let starts = input.trees.reduce([[UInt64]]([[]])) { starts, tree in
      let ways = spellings(tree)
      return starts.flatMap { start in ways.map { more in start + more } }
    }
    let numbers = input.numbers.map { number in spelled(number) }
    let drawn = starts.compactMap { start in replayed(inputs, readAs(start + numbers)) }
    return drawn.filter { found in found.value == input }.map(\.choices)
      .min { one, other in shortlex(one, other) == .before }
  }

  /// Every run of choices that might draw `tree`.
  private func spellings(_ tree: KeyedTree) -> [[UInt64]] {
    switch way {
    case .any: return [Self.byType(tree)]
    case .valid where program.isColoured:
      guard let height = tree.height else { return [] }
      let form = TreeForm(height: height, mayBeRed: false)
      return [[UInt64(height)] + Self.redBlack(tree, .all, form)]
    case .valid: return [Self.search(tree, .all)]
    case .built:
      return orders(tree.entries).filter { order in built(order) == tree }.map(Self.built)
    }
  }

  private static func byType(_ tree: KeyedTree) -> [UInt64] {
    guard let top = tree.top else { return [0] }
    let colour: [UInt64] = top.colour.map { colour in [colour == .black ? 1 : 0] } ?? []
    let entry = [spelled(top.key), spelled(top.value)]
    return [1] + colour + byType(top.left) + entry + byType(top.right)
  }

  private static func search(_ tree: KeyedTree, _ room: KeyRoom) -> [UInt64] {
    // No room, no choice.
    guard let top = tree.top else { return room.isEmpty ? [] : [0] }
    let start = [1, spelled(top.key, in: room.keys), spelled(top.value)]
    return start + search(top.left, room.below(top.key)) + search(top.right, room.above(top.key))
  }

  private static func redBlack(
    _ tree: KeyedTree, _ room: KeyRoom, _ form: TreeForm
  ) -> [UInt64] {
    let isRed = tree.top?.colour == .red
    let flag: [UInt64] = form.mayBeRed(in: room) ? [isRed ? 1 : 0] : []
    guard let top = tree.top else { return flag }
    let below = form.below(red: isRed)
    let key = spelled(top.key, in: room.middle(below.height).keys)
    return flag + [key, spelled(top.value)] + redBlack(top.left, room.below(top.key), below)
      + redBlack(top.right, room.above(top.key), below)
  }

  private static func built(_ entries: [KeyedEntry]) -> [UInt64] {
    entries.flatMap { entry in [1, spelled(entry.key), spelled(entry.value)] } + [0]
  }
}

/// Every order of `entries`.
private func orders(_ entries: [KeyedEntry]) -> [[KeyedEntry]] {
  if entries.isEmpty { return [[]] }
  return entries.indices.flatMap { first in
    var rest = entries
    let first = rest.remove(at: first)
    return orders(rest).map { rest in [first] + rest }
  }
}

/// Choices of `values`, each to be read under the bound it's drawn with.
func readAs(_ values: [UInt64]) -> [Choice] {
  values.map { value in Choice(value: value, bound: .max) }
}

/// What `choices` draw, with the choices it read; nil where the domain rejects them.
func replayed<Value>(
  _ domain: Made<Value>, _ choices: [Choice]
) -> (value: Value, choices: [Choice])? {
  let source = Source.replay(choices)
  let value = source.draw(domain)
  guard source.refusal == nil, source.rejected == nil else { return nil }
  return (value, source.choices.choices)
}
