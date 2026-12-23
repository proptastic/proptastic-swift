// The recursive guide: a printer that drops the brackets a subtraction needs, a search tree whose
// branches are told which keys are left, and how JSON and folders are drawn.
import Proptastic
import Testing

// snippet: nested-expressions
indirect enum Expr: Equatable {
  case num(Int)
  case minus(Expr, Expr)
}
// end snippet

// snippet: nested-print
func printed(_ expr: Expr) -> String {
  switch expr {
  case .num(let value): "\(value)"
  case .minus(let left, let right): "\(printed(left)) - \(printed(right))"
  }
}
// end snippet

/// Reads what `printed` writes, from the left, as every calculator does.
func parsed(_ text: String) -> Expr {
  let numbers = text.split(separator: " - ").map { number in Expr.num(Int(number) ?? -1) }
  return numbers.dropFirst().reduce(numbers[0]) { left, right in .minus(left, right) }
}

// snippet: nested-drawn
func expressions() -> Recursive<Expr> {
  let numbers = integers().atLeast(0).atMost(99).map(Expr.num)
  return recursive(numbers) { inner in domain(inner, inner, into: Expr.minus) }
}
// end snippet

// snippet: nested-tree
indirect enum Tree {
  case empty
  case node(Tree, Int, Tree)
}
// end snippet

func keys(_ tree: Tree) -> [Int] {
  guard case .node(let left, let key, let right) = tree else { return [] }
  return keys(left) + [key] + keys(right)
}

// snippet: nested-remove
func remove(_ key: Int, from tree: Tree) -> Tree {
  guard case .node(let left, let own, let right) = tree else { return tree }
  if key < own { return .node(remove(key, from: left), own, right) }
  if key > own { return .node(left, own, remove(key, from: right)) }
  if case .empty = left { return right }
  return left  // loses the right branch
}
// end snippet

// snippet: nested-told
func trees() -> Recursive<Tree> {
  recursive((low: 0, high: 9)) { keys, inner in
    domain { source in
      if keys.low > keys.high || !source.draw(booleans()) { return .empty }
      let key = source.draw(integers().atLeast(keys.low).atMost(keys.high))
      let left = source.draw(inner((low: keys.low, high: key - 1)))
      let right = source.draw(inner((low: key + 1, high: keys.high)))
      return .node(left, key, right)
    }
  }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct RecursiveFailingTests {
  // snippet: nested-reads-back
  @Test func whatIsPrintedReadsBack() async {
    await forAll(expressions()).check { expr in
      #expect(parsed(printed(expr)) == expr)
    }
  }
  // end snippet

  // snippet: nested-only-that-key
  @Test func removingAKeyKeepsTheOthers() async {
    let anyKey = integers().atLeast(0).atMost(9).named("key")
    await forAll(trees().named("tree"), anyKey).tries(1_000).check { tree, key in
      let others = keys(tree).filter { each in each != key }
      #expect(keys(remove(key, from: tree)) == others)
    }
  }
  // end snippet
}

// snippet: nested-json
indirect enum Json {
  case bool(Bool)
  case number(Int)
  case text(String)
  case list([Json])
  case object([String: Json])
}

func json() -> Recursive<Json> {
  let plain = oneOf(
    booleans().map(Json.bool),
    integers().map(Json.number),
    strings().map(Json.text))
  return recursive(plain) { inner in
    oneOf(lists(inner).map(Json.list), maps(strings(), inner).map(Json.object))
  }
}
// end snippet

// snippet: nested-folders
struct Folder {
  let name: String
  let inside: [Folder]
}

func folders() -> Recursive<Folder> {
  let names = elements("docs", "old", "src", "tmp")
  let empty = names.map { name in Folder(name: name, inside: []) }
  return recursive(empty) { inner in
    domain(names, lists(inner), into: Folder.init)
  }
}
// end snippet

func levels(_ json: Json) -> Int {
  switch json {
  case .bool, .number, .text: 0
  case .list(let items): 1 + (items.map(levels).max() ?? 0)
  case .object(let entries): 1 + (entries.values.map(levels).max() ?? 0)
  }
}

func below(_ folder: Folder) -> Int {
  folder.inside.map { each in 1 + below(each) }.max() ?? 0
}

@Suite struct RecursiveTests {
  @Test func jsonHoldsAtMostFourLevels() async {
    await forAll(json()).check { json in #expect(levels(json) <= 4) }
  }

  @Test func foldersHoldAtMostFourLevels() async {
    await forAll(folders()).check { folder in #expect(below(folder) <= 4) }
  }
}
