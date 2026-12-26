@testable import Proptastic

/// A program of trees under test: its tasks, its operations with a bug planted, and its trees
/// drawn. The properties are from "How to Specify It!".
enum TreeProgram: String {
  case searchTrees = "bst"
  case redBlackTrees = "rbt"

  var isColoured: Bool { self == .redBlackTrees }

  func insert(_ bug: String, _ entry: KeyedEntry, _ tree: KeyedTree) -> KeyedTree {
    isColoured
      ? RedBlackTrees(bug: bug).insert(entry, tree) : BinarySearchTrees.insert(bug, entry, tree)
  }

  /// `tree` without `key`; throws where the bug left it a shape the program has no case for,
  /// which fails.
  func delete(_ bug: String, _ key: Int32, _ tree: KeyedTree) throws(NoCase) -> KeyedTree {
    isColoured
      ? try RedBlackTrees(bug: bug).delete(key, tree) : BinarySearchTrees.delete(bug, key, tree)
  }

  func isValid(_ tree: KeyedTree) -> Bool {
    isColoured ? tree.isBalanced : tree.isInOrder
  }
}

extension TreeProgram: Benchmark {
  var name: String { rawValue }
  var everyday: Int { 4 }

  func tasks() throws -> [PlantedBug<TreeInput>] {
    try PlantedBug.table("\(name).txt", TreeInput.init(reading:))
  }

  func inputs(_ way: TreeWay, _ task: PlantedBug<TreeInput>) -> Made<TreeInput> {
    TreeDraws(program: self, way: way).inputs(TreeProperty.of(task))
  }

  func choices(
    _ way: TreeWay, _ task: PlantedBug<TreeInput>, of input: TreeInput
  ) -> [Choice]? {
    TreeDraws(program: self, way: way).choices(TreeProperty.of(task), of: input)
  }

  func valid(_ task: PlantedBug<TreeInput>, _ input: TreeInput) -> Bool {
    input.trees.allSatisfy(isValid)
  }

  func holds(_ task: PlantedBug<TreeInput>, _ input: TreeInput) -> Bool {
    let ran = TreeRun(program: self, bug: task.bug, input: input)
    return (try? TreeProperty.of(task).holds(ran)) ?? false
  }

  func size(_ input: TreeInput) -> Int { NumberOrder.size(input) }

  func failures(
    _ task: PlantedBug<TreeInput>, ofSize size: Int, _ known: TreeShelf
  ) -> [TreeInput] {
    var failures: [TreeInput] = []
    let property = TreeProperty.of(task)
    known.each(of: property, isColoured, size) { input in
      let ran = TreeRun(program: self, bug: task.bug, input: input)
      if (try? property.holds(ran)) != true { failures.append(input) }
    }
    return failures
  }

  /// The smallest failures of the tasks the paper prints none for, every one of the smallest
  /// size, as `TreeShelf`'s search found them.
  func ours(_ task: PlantedBug<TreeInput>) throws -> [TreeInput] {
    isColoured ? try task.listed(in: "rbt-ours.txt", TreeInput.init(reading:)) : []
  }
}

/// A property given `input`, its operations a program's with a bug planted.
struct TreeRun {
  let program: TreeProgram
  let bug: String
  let input: TreeInput

  func tree(_ at: Int) -> KeyedTree { input.trees[at] }

  func number(_ at: Int) -> Int32 { input.numbers[at] }

  func inserted(_ key: Int32, _ value: Int32, _ tree: KeyedTree) -> KeyedTree {
    program.insert(bug, KeyedEntry(key, value), tree)
  }

  func deleted(_ key: Int32, _ tree: KeyedTree) throws(NoCase) -> KeyedTree {
    try program.delete(bug, key, tree)
  }

  /// Two trees as one: only the search trees' tasks join any.
  func union(_ one: KeyedTree, _ other: KeyedTree) -> KeyedTree {
    BinarySearchTrees.union(bug, one, other)
  }
}

/// A property, by how many trees and numbers it's given and whether it holds of them.
struct TreeProperty: Sendable {
  let trees: Int
  let numbers: Int
  let holds: @Sendable (TreeRun) throws(NoCase) -> Bool

  static func of(_ task: PlantedBug<TreeInput>) -> TreeProperty {
    guard let property = all[task.property] else {
      preconditionFailure("no property is \(task.property)")
    }
    return property
  }

  private static let all = [validity, lookups, models, inserts, deletes, unions]
    .reduce(into: [:]) { all, some in all.merge(some) { one, _ in one } }

  private init(
    _ trees: Int, _ numbers: Int, _ holds: @escaping @Sendable (TreeRun) throws(NoCase) -> Bool
  ) {
    self.trees = trees
    self.numbers = numbers
    self.holds = holds
  }
}

/// Whether both trees have the same entries, whatever their shapes.
private func alike(_ one: KeyedTree, _ other: KeyedTree) -> Bool {
  one.entries == other.entries
}

/// `tree`'s entries, `key`'s taken out, then put in with `value`, if any.
private func entries(of tree: KeyedTree, _ key: Int32, _ value: Int32?) -> [KeyedEntry] {
  let kept = tree.entries.filter { entry in entry.key != key }
  return (kept + (value.map { value in [KeyedEntry(key, value)] } ?? [])).sorted()
}

/// Both trees' entries in order, the first's where both have a key.
private func merged(_ one: KeyedTree, _ other: KeyedTree) -> [KeyedEntry] {
  let more = other.entries.filter { entry in one.value(at: entry.key) == nil }
  return (one.entries + more).sorted()
}

extension TreeProperty {
  private static let validity: [String: TreeProperty] = [
    "InsertValid": TreeProperty(1, 2) { ran in
      ran.program.isValid(ran.inserted(ran.number(0), ran.number(1), ran.tree(0)))
    },
    "DeleteValid": TreeProperty(1, 1) { ran throws(NoCase) in
      ran.program.isValid(try ran.deleted(ran.number(0), ran.tree(0)))
    },
    "UnionValid": TreeProperty(2, 0) { ran in
      ran.program.isValid(ran.union(ran.tree(0), ran.tree(1)))
    },
  ]

  private static let lookups: [String: TreeProperty] = [
    "InsertPost": TreeProperty(1, 3) { ran in
      let (key, other, value) = (ran.number(0), ran.number(1), ran.number(2))
      let kept = key == other ? value : ran.tree(0).value(at: other)
      return ran.inserted(key, value, ran.tree(0)).value(at: other) == kept
    },
    "DeletePost": TreeProperty(1, 2) { ran throws(NoCase) in
      let (key, other) = (ran.number(0), ran.number(1))
      let kept = key == other ? nil : ran.tree(0).value(at: other)
      return try ran.deleted(key, ran.tree(0)).value(at: other) == kept
    },
    "UnionPost": TreeProperty(2, 1) { ran in
      let (one, other, key) = (ran.tree(0), ran.tree(1), ran.number(0))
      return ran.union(one, other).value(at: key) == one.value(at: key) ?? other.value(at: key)
    },
  ]

  private static let models: [String: TreeProperty] = [
    "InsertModel": TreeProperty(1, 2) { ran in
      let (tree, key, value) = (ran.tree(0), ran.number(0), ran.number(1))
      return ran.inserted(key, value, tree).entries == entries(of: tree, key, value)
    },
    "DeleteModel": TreeProperty(1, 1) { ran throws(NoCase) in
      let (tree, key) = (ran.tree(0), ran.number(0))
      return try ran.deleted(key, tree).entries == entries(of: tree, key, nil)
    },
    "UnionModel": TreeProperty(2, 0) { ran in
      ran.union(ran.tree(0), ran.tree(1)).entries == merged(ran.tree(0), ran.tree(1))
    },
  ]

  private static let inserts: [String: TreeProperty] = [
    "InsertInsert": TreeProperty(1, 4) { ran in
      let (key, other) = (ran.number(0), ran.number(1))
      let (value, otherValue) = (ran.number(2), ran.number(3))
      let once = ran.inserted(key, value, ran.tree(0))
      let expected = key == other ? once : ran.inserted(other, otherValue, once)
      let before = ran.inserted(other, otherValue, ran.tree(0))
      return alike(ran.inserted(key, value, before), expected)
    },
    "InsertDelete": TreeProperty(1, 3) { ran throws(NoCase) in
      let (key, other, value) = (ran.number(0), ran.number(1), ran.number(2))
      let once = ran.inserted(key, value, ran.tree(0))
      let expected = key == other ? once : try ran.deleted(other, once)
      return alike(ran.inserted(key, value, try ran.deleted(other, ran.tree(0))), expected)
    },
    "InsertUnion": TreeProperty(2, 2) { ran in
      let (one, other, key, value) = (ran.tree(0), ran.tree(1), ran.number(0), ran.number(1))
      let first = ran.inserted(key, value, ran.union(one, other))
      return alike(first, ran.union(ran.inserted(key, value, one), other))
    },
  ]

  private static let deletes: [String: TreeProperty] = [
    "DeleteInsert": TreeProperty(1, 3) { ran throws(NoCase) in
      let (key, other, value) = (ran.number(0), ran.number(1), ran.number(2))
      let once = try ran.deleted(key, ran.tree(0))
      let expected = key == other ? once : ran.inserted(other, value, once)
      return alike(try ran.deleted(key, ran.inserted(other, value, ran.tree(0))), expected)
    },
    "DeleteDelete": TreeProperty(1, 2) { ran throws(NoCase) in
      let (tree, key, other) = (ran.tree(0), ran.number(0), ran.number(1))
      let first = try ran.deleted(key, try ran.deleted(other, tree))
      return alike(first, try ran.deleted(other, try ran.deleted(key, tree)))
    },
    "DeleteUnion": TreeProperty(2, 1) { ran throws(NoCase) in
      let (one, other, key) = (ran.tree(0), ran.tree(1), ran.number(0))
      let whole = try ran.deleted(key, ran.union(one, other))
      return alike(whole, ran.union(try ran.deleted(key, one), try ran.deleted(key, other)))
    },
  ]

  private static let unions: [String: TreeProperty] = [
    "UnionDeleteInsert": TreeProperty(2, 2) { ran throws(NoCase) in
      let (one, other, key, value) = (ran.tree(0), ran.tree(1), ran.number(0), ran.number(1))
      let moved = ran.union(try ran.deleted(key, one), ran.inserted(key, value, other))
      return alike(moved, ran.inserted(key, value, ran.union(one, other)))
    },
    "UnionUnionIdem": TreeProperty(1, 0) { ran in
      alike(ran.union(ran.tree(0), ran.tree(0)), ran.tree(0))
    },
    // The one property that asks for the same shape too.
    "UnionUnionAssoc": TreeProperty(3, 0) { ran in
      let (one, two, three) = (ran.tree(0), ran.tree(1), ran.tree(2))
      return ran.union(ran.union(one, two), three) == ran.union(one, ran.union(two, three))
    },
  ]
}
