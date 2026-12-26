import Foundation
import Testing

@testable import Proptastic

/// How many seeds to shrink a failure from for each task, where a person asks to measure.
private let measuring = ProcessInfo.processInfo.environment["PROPTASTIC_CHALLENGE_SEEDS"]
  .flatMap(UInt64.init)

/// How many tries look for a failure, measuring: a red-black tree drawn by its type is seldom
/// valid.
private let measuredTries = 100_000

/// How many seeds have to find nothing before a task's other seeds aren't tried.
private let hopeless = 3

/// Which of the tasks to measure: every one, or, with `PROPTASTIC_CHALLENGE_PART=2/4`, the second
/// of each four, so four processes share them.
private struct Part {
  /// The first task's place, and how many on the next is.
  var first = 0
  var step = 1

  init() {
    let part = ProcessInfo.processInfo.environment["PROPTASTIC_CHALLENGE_PART"] ?? "1/1"
    let numbers = part.split(separator: "/").compactMap { number in Int(number) }
    if numbers.count == 2 { (first, step) = (numbers[0] - 1, numbers[1]) }
  }
}

/// One failure found and shrunk.
private struct Ended<Input> {
  let before: Input
  let after: Input
  let choices: [Choice]
  /// How many times shrinking ran the property.
  let runs: Int
}

/// Where a shrink stopped.
private enum Stopped: String {
  case smallest = "Smallest"
  /// Short of choices that are simpler, as the shrinker orders them, and draw a smallest one.
  case early = "Early"
  /// At choices simpler than any that draw a smallest one.
  case drawing = "Drawing"
}

/// How one failure's shrink compares with the smallest failures.
private struct Compared {
  /// How far from the printed answer, or the first of the smallest: before and after.
  let printed: (Int, Int)
  /// How far from the nearest of the smallest: before and after.
  let nearest: (Int, Int)
  let stopped: Stopped
  /// The simplest choices that draw a smallest failure, if any do.
  let simplest: [Choice]?
}

/// A task of a benchmark, its inputs drawn one way.
private struct Measured<Program: Benchmark> {
  let program: Program
  let way: Program.Way
  let task: PlantedBug<Program.Input>
  let domain: Made<Program.Input>

  init(_ program: Program, _ way: Program.Way, _ task: PlantedBug<Program.Input>) {
    (self.program, self.way, self.task) = (program, way, task)
    domain = program.inputs(way, task)
  }

  /// The first failure from `seed`, and what it shrank to, found and shrunk as a run does; nil
  /// where no try fails.
  func ended(_ seed: UInt64) async -> Ended<Program.Input>? {
    guard let choices = failure(seed), case .failed(let start) = tried(.spanned(choices)),
      let before = replayed(domain, choices)
    else { return nil }
    let shrunk = await shrunkRelated(
      start, seeing: .replaying { source in tried(source()) })
    guard let after = replayed(domain, shrunk.choices.choices) else { return nil }
    return Ended(
      before: before.value, after: after.value, choices: after.choices, runs: shrunk.runs)
  }

  /// The choices of the first try from `seed` that fails.
  private func failure(_ seed: UInt64) -> [Choice]? {
    var stream = SplitMix64(seed: streamSeed(Seed(seed), name: task.name))
    for _ in 0..<(measuring == nil ? program.everydayTries : measuredTries) {
      let source = Source.random(stream.next())
      if program.fails(task, source.draw(domain)) { return source.choices.choices }
    }
    return nil
  }

  /// One try of the property on what `source` draws, in the span of a property's draw.
  private func tried(_ source: Source) -> ShrinkTest.Ran {
    let input = source.draw(domain, in: .draw)
    guard source.refusal == nil, source.rejected == nil, program.fails(task, input) else {
      return .passed(source.drew)
    }
    return .failed(source.typed)
  }

  func compared(
    _ ended: Ended<Program.Input>, with smallest: [Program.Input]
  ) -> Compared {
    let far = { (input: Program.Input) in
      smallest.map { one in TreeDistance.between(input, one) }
    }
    let (before, after) = (far(ended.before), far(ended.after))
    let drawn = smallest.compactMap { input in program.choices(way, task, of: input) }
    let simplest = drawn.min { one, other in shortlex(one, other) == .before }
    let isEarly = simplest.map { choices in shortlex(choices, ended.choices) == .before }
    let stopped: Stopped =
      smallest.contains(ended.after) ? .smallest : isEarly == true ? .early : .drawing
    return Compared(
      printed: (before[0], after[0]), nearest: (before.min() ?? 0, after.min() ?? 0),
      stopped: stopped, simplest: simplest)
  }

  /// What would have taken a shrink that stopped at `ended`'s choices further.
  private func further(_ ended: Ended<Program.Input>) -> ClosestChange {
    ClosestChange.to(ended.choices.map(\.value)) { candidate in
      guard let drawn = replayed(domain, readAs(candidate)) else { return false }
      return shortlex(drawn.choices, ended.choices) == .before && program.fails(task, drawn.value)
    }
  }

  /// Prints a line for each seed's shrink.
  func print(_ seeds: UInt64, _ smallest: [Program.Input]) async {
    var unsolved = 0
    // What would have taken each end further, the same however it was reached.
    var known: [Program.Input: ClosestChange] = [:]
    for seed in 1...seeds {
      if unsolved == hopeless && seed == UInt64(hopeless) + 1 { return }
      let place = [program.name, way.rawValue, task.property, task.bug, "\(seed)"]
      guard let ended = await ended(seed) else {
        unsolved += 1
        written(place + ["Unsolved"])
        continue
      }
      let compared = smallest.isEmpty ? nil : compared(ended, with: smallest)
      written(place + line(ended, compared))
      guard let compared, compared.stopped != .smallest else { continue }
      let change = known[ended.after] ?? further(ended)
      known[ended.after] = change
      written(place + ["Further", change.kind, "\(change.choices)"])
    }
  }
}

/// Prints a measured line, tab-separated.
private func written(_ parts: [String]) {
  print(parts.joined(separator: "\t"))
}

/// What a measured task says: where it stopped, how far from the printed answer before and after,
/// how far from the nearest smallest before and after, the runs, the input before and after, and
/// the choices it ended at, then the simplest that draw a smallest failure.
private func line<Input: CustomStringConvertible>(
  _ ended: Ended<Input>, _ compared: Compared?
) -> [String] {
  let shrink = [
    "\(ended.runs)", ended.before.description, ended.after.description,
    Choices(ended.choices).text,
  ]
  guard let compared else { return ["Unknown", "", "", "", ""] + shrink + [""] }
  let (printed, nearest) = (compared.printed, compared.nearest)
  let far = [printed.0, printed.1, nearest.0, nearest.1].map(\.description)
  let simplest = compared.simplest.map { choices in Choices(choices).text } ?? ""
  return [compared.stopped.rawValue] + far + shrink + [simplest]
}

/// Runs each job on a thread of its own with a deep stack: a bug can grow a term to a thousand
/// abstractions inside one another, whose type a thread of Swift's pool, with 512 KB, has no room
/// to find.
private final class DeepStack: TaskExecutor {
  func enqueue(_ job: consuming ExecutorJob) {
    let job = UnownedJob(job)
    let thread = Thread { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    thread.stackSize = 64 << 20
    thread.start()
  }
}

/// Shrinks `program`'s tasks, their inputs drawn by `way`. Where a person asks to measure, every
/// one from as many seeds, each printed; else a few, `least` of which must end at a smallest
/// failure, as they do today.
private func measure<Program: Benchmark>(
  _ program: Program, _ way: Program.Way, _ least: Int
) async throws {
  let reached = try await withTaskExecutorPreference(DeepStack()) {
    try await reached(program, way)
  }
  #expect(measuring != nil || reached >= least, "\(reached) ended at a smallest failure")
}

/// How many of the everyday run's tasks ended at a smallest failure; none measuring, which prints
/// each.
private func reached<Program: Benchmark>(
  _ program: Program, _ way: Program.Way
) async throws -> Int {
  let known = Program.Known()
  let tasks = try program.tasks()
  let part = Part()
  let (first, step) = measuring == nil ? (0, program.everyday) : (part.first, part.step)
  var reached = 0
  for at in stride(from: first, to: tasks.count, by: step) {
    let smallest = try program.answers(tasks[at], known)
    let measured = Measured(program, way, tasks[at])
    if let seeds = measuring {
      await measured.print(seeds, smallest)
    } else if let ended = await measured.ended(1), smallest.contains(ended.after) {
      reached += 1
    }
  }
  return reached
}

/// "Evaluating Shrinking" (arXiv 2608.09935): how far from the smallest failure shrinking ends,
/// for each property and planted bug of its binary search trees and red-black trees, drawn three
/// ways, and its simply typed lambda calculus and System F with subtyping, drawn two. The
/// programs, the bugs and the properties are proptastic-rs's, written there from "How to Specify
/// It!", textbooks and the paper's printed answers alone.
///
/// `PROPTASTIC_CHALLENGE_SEEDS=20` shrinks a failure from that many seeds for each task, and
/// prints a line for each, tab-separated, as proptastic-rs does, so the two compare line by line:
/// the program, the way its inputs are drawn, the property, the bug, the seed, then what `line`
/// says; and for a miss a second line, `Further`, with the least change to its choices that would
/// have taken it on, and the choices after it.
@Suite struct EvaluatingShrinkingTests {
  @Test func searchTreesOfAnyShapeShrink() async throws {
    try await measure(TreeProgram.searchTrees, .any, 10)
  }

  @Test func validSearchTreesShrink() async throws {
    try await measure(TreeProgram.searchTrees, .valid, 13)
  }

  @Test func searchTreesBuiltByInsertsShrink() async throws {
    try await measure(TreeProgram.searchTrees, .built, 14)
  }

  @Test func redBlackTreesOfAnyShapeShrink() async throws {
    try await measure(TreeProgram.redBlackTrees, .any, 7)
  }

  @Test func validRedBlackTreesShrink() async throws {
    try await measure(TreeProgram.redBlackTrees, .valid, 7)
  }

  @Test func redBlackTreesBuiltByInsertsShrink() async throws {
    try await measure(TreeProgram.redBlackTrees, .built, 7)
  }

  @Test func lambdaTermsOfAnyShapeShrink() async throws {
    try await measure(LambdaCalculus(), .any, 13)
  }

  @Test func wellTypedLambdaTermsShrink() async throws {
    try await measure(LambdaCalculus(), .valid, 12)
  }

  /// Only measured, as hardly any term drawn by type has a type: a hundred thousand tries seldom
  /// find a failure, so every day it would shrink nothing.
  @Test(.enabled(if: measuring != nil, "only measured: PROPTASTIC_CHALLENGE_SEEDS=20"))
  func systemFTermsOfAnyShapeShrink() async throws {
    try await measure(SystemF(), .any, 0)
  }

  @Test func wellTypedSystemFTermsShrink() async throws {
    try await measure(SystemF(), .valid, 6)
  }
}
