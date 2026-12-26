import Foundation

@testable import Proptastic

/// What the harness asks of a benchmark's program, whatever its property is given.
protocol Benchmark: Sendable {
  /// What a property is given, printed as the paper prints it.
  associatedtype Input: Hashable, CustomStringConvertible, TreeLabelled
  /// The ways to draw it, each named as a measured line names it.
  associatedtype Way: RawRepresentable<String>, Sendable
  /// What a search keeps between tasks.
  associatedtype Known: Shelf

  /// Every how many tasks the everyday run shrinks one, from one seed, to stay quick.
  var everyday: Int { get }
  /// How many tries it looks for a failure in, fewer than a person who measures gives it.
  var everydayTries: Int { get }
  var name: String { get }

  func tasks() throws -> [PlantedBug<Input>]

  /// What the task's property is given, drawn by `way`: several draws, as its own arguments would
  /// be.
  func inputs(_ way: Way, _ task: PlantedBug<Input>) -> Made<Input>

  /// The simplest choices that draw `input` by `way`, if any do.
  func choices(_ way: Way, _ task: PlantedBug<Input>, of input: Input) -> [Choice]?

  /// The property's precondition.
  func valid(_ task: PlantedBug<Input>, _ input: Input) -> Bool

  /// Whether the property holds of `input`, which is valid.
  func holds(_ task: PlantedBug<Input>, _ input: Input) -> Bool

  func size(_ input: Input) -> Int

  /// Every failure of size `size`.
  func failures(_ task: PlantedBug<Input>, ofSize size: Int, _ known: Known) -> [Input]

  /// The smallest failures of a task, as we found them before: where the paper prints none, or
  /// where a search for those tied with the printed one, which is first, takes too long.
  func ours(_ task: PlantedBug<Input>) throws -> [Input]
}

/// Inputs of each size a search made, kept, as larger ones hold them.
protocol Shelf {
  init()
}

extension Benchmark {
  var everydayTries: Int { 2_000 }

  func ours(_ task: PlantedBug<Input>) throws -> [Input] { [] }

  /// Whether the property fails on `input`, which must be valid to be given to it.
  func fails(_ task: PlantedBug<Input>, _ input: Input) -> Bool {
    valid(task, input) && !holds(task, input)
  }

  /// Every failure of the smallest size up to `most` that has any; none where none has.
  func smallest(_ task: PlantedBug<Input>, upTo most: Int, _ known: Known) -> [Input] {
    (0...most).lazy.map { size in failures(task, ofSize: size, known) }
      .first { failures in !failures.isEmpty } ?? []
  }

  /// The smallest failures of `task`, the printed one first; none where neither the paper nor we
  /// know one that fails.
  func answers(_ task: PlantedBug<Input>, _ known: Known) throws -> [Input] {
    let ours = try ours(task)
    guard ours.isEmpty, let printed = task.printed else { return ours }
    var all = smallest(task, upTo: size(printed), known)
    if let at = all.firstIndex(of: printed) { all.swapAt(0, at) }
    return all
  }
}

/// A bug, a property it breaks, and the smallest failure the paper prints, if it found one.
struct PlantedBug<Input> {
  let property: String
  let bug: String
  let printed: Input?

  var name: String { "\(property) \(bug)" }

  /// This task with no bug planted.
  var sound: PlantedBug { PlantedBug(property: property, bug: "", printed: nil) }

  /// The tasks in the answer table `name`, one a line: its property, its bug and the answer, `-`
  /// where there's none.
  static func table(_ name: String, _ answer: (String) throws -> Input) throws -> [PlantedBug] {
    let file = answerTables.appendingPathComponent(name)
    let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
    return try lines.map { line in
      let words = line.split(separator: " ", maxSplits: 2).map(String.init)
      guard words.count == 3 else { throw UnreadableAnswer(text: String(line)) }
      return PlantedBug(
        property: words[0], bug: words[1], printed: words[2] == "-" ? nil : try answer(words[2]))
    }
  }

  /// The answers the table `name` gives this task, every one of the smallest size.
  func listed(in name: String, _ answer: (String) throws -> Input) throws -> [Input] {
    try Self.table(name, answer).filter { one in one.name == self.name }.compactMap(\.printed)
  }
}

/// The answer tables' folder, the same files as proptastic-rs's.
private let answerTables = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  .deletingLastPathComponent().appendingPathComponent("Fixtures/evaluating")

/// An answer that isn't in the paper's notation.
struct UnreadableAnswer: Error {
  let text: String
}

/// The words of an answer as the paper prints it. Its brackets and commas only group, as each
/// word takes a set number of parts, so they're left out.
struct AnswerWords {
  private let text: String
  private var left: ArraySlice<Substring>

  init(_ text: String) {
    self.text = text
    left = text.split { character in "(), ".contains(character) }[...]
  }

  /// The next word, not taken; nil at the end.
  var peeked: Substring? { left.first }

  var unreadable: UnreadableAnswer { UnreadableAnswer(text: text) }

  mutating func next() throws -> Substring {
    guard let word = left.popFirst() else { throw unreadable }
    return word
  }

  mutating func number() throws -> Int32 {
    guard let number = Int32(try next()) else { throw unreadable }
    return number
  }

  /// `read`'s answer, which has to take every word.
  static func whole<Answer>(
    _ text: String, _ read: (inout AnswerWords) throws -> Answer
  ) throws -> Answer {
    var words = AnswerWords(text)
    let answer = try read(&words)
    guard words.left.isEmpty else { throw words.unreadable }
    return answer
  }
}
