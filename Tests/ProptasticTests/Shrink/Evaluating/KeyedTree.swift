/// A red-black tree's node's colour.
enum TreeColour: Hashable, Sendable {
  case red
  case black
}

/// A key and the value at it.
struct KeyedEntry: Hashable, Comparable, Sendable {
  let key: Int32
  let value: Int32

  init(_ key: Int32, _ value: Int32) {
    self.key = key
    self.value = value
  }

  static func < (one: KeyedEntry, other: KeyedEntry) -> Bool {
    (one.key, one.value) < (other.key, other.value)
  }
}

/// Where a key is beside a node's.
enum KeySide {
  case below
  case same
  case above

  init(of key: Int32, from other: Int32) {
    self = key < other ? .below : key == other ? .same : .above
  }

  var mirrored: KeySide {
    switch self {
    case .below: .above
    case .same: .same
    case .above: .below
    }
  }
}

/// The trees the benchmark's programs keep: keys and values in order, each node with a colour in
/// a red-black tree and none in a search tree. Read from the paper's notation, and drawn by it.
indirect enum KeyedTree: Hashable, Sendable {
  case empty
  case node(KeyedNode)

  static func node(_ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree) -> KeyedTree {
    .node(KeyedNode(colour: nil, left: left, entry: entry, right: right))
  }

  static func coloured(
    _ colour: TreeColour?, _ left: KeyedTree, _ entry: KeyedEntry, _ right: KeyedTree
  ) -> KeyedTree {
    .node(KeyedNode(colour: colour, left: left, entry: entry, right: right))
  }

  /// Its top node; nil where it's empty.
  var top: KeyedNode? {
    guard case .node(let node) = self else { return nil }
    return node
  }

  func value(at key: Int32) -> Int32? {
    guard case .node(let node) = self else { return nil }
    switch KeySide(of: key, from: node.key) {
    case .below: return node.left.value(at: key)
    case .same: return node.value
    case .above: return node.right.value(at: key)
    }
  }

  /// The entries, left to right.
  var entries: [KeyedEntry] {
    var all: [KeyedEntry] = []
    gather(&all)
    return all
  }

  private func gather(_ all: inout [KeyedEntry]) {
    guard case .node(let node) = self else { return }
    node.left.gather(&all)
    all.append(node.entry)
    node.right.gather(&all)
  }

  /// Whether every key is above the ones to its left: the order holds in each subtree exactly
  /// where it holds in the whole.
  var isInOrder: Bool {
    let entries = entries
    return zip(entries, entries.dropFirst()).allSatisfy { one, next in one.key < next.key }
  }
}

struct KeyedNode: Hashable, Sendable {
  let colour: TreeColour?
  let left: KeyedTree
  let entry: KeyedEntry
  let right: KeyedTree

  var key: Int32 { entry.key }
  var value: Int32 { entry.value }
}

/// As the paper prints one: `(T (B) (E) 0 0 (E))`, a search tree's with no colour.
extension KeyedTree: CustomStringConvertible {
  var description: String {
    guard case .node(let node) = self else { return "(E)" }
    let colour = node.colour.map { colour in colour == .red ? "(R) " : "(B) " } ?? ""
    return "(T \(colour)\(node.left) \(node.key) \(node.value) \(node.right))"
  }
}

extension KeyedTree {
  /// The tree at the start of `words`, taken off them.
  init(_ words: inout AnswerWords) throws {
    switch try words.next() {
    case "E":
      self = .empty
    case "T":
      let colour = try Self.colour(&words)
      let left = try KeyedTree(&words)
      let entry = KeyedEntry(try words.number(), try words.number())
      self = .coloured(colour, left, entry, try KeyedTree(&words))
    default:
      throw words.unreadable
    }
  }

  private static func colour(_ words: inout AnswerWords) throws -> TreeColour? {
    guard let word = words.peeked, word == "R" || word == "B" else { return nil }
    return try words.next() == "R" ? .red : .black
  }
}

extension KeyedTree: TreeLabelled {
  func label(_ all: inout LabelTree) {
    guard case .node(let node) = self else { return all.leaf(.empty) }
    all.parent(.node) { all in
      if let colour = node.colour { all.leaf(.colour(colour)) }
      node.left.label(&all)
      node.key.label(&all)
      node.value.label(&all)
      node.right.label(&all)
    }
  }
}

/// What a property is given: its trees, then its numbers.
struct TreeInput: Hashable, CustomStringConvertible {
  var trees: [KeyedTree] = []
  var numbers: [Int32] = []

  /// As the paper prints it: a property of one tree alone is given it bare, any other a tuple.
  var description: String {
    let parts = trees.map(\.description) + numbers.map(\.description)
    return parts.count == 1 ? parts[0] : "(\(parts.joined(separator: ",")))"
  }
}

extension TreeInput {
  /// The input the paper prints as `text`.
  init(reading text: String) throws {
    self = try AnswerWords.whole(text) { words in
      var input = TreeInput()
      while let word = words.peeked {
        if word == "T" || word == "E" {
          input.trees.append(try KeyedTree(&words))
        } else {
          input.numbers.append(try words.number())
        }
      }
      return input
    }
  }
}

extension TreeInput: TreeLabelled {
  func label(_ all: inout LabelTree) {
    all.parent(.input) { all in
      for tree in trees { tree.label(&all) }
      for number in numbers { number.label(&all) }
    }
  }
}
