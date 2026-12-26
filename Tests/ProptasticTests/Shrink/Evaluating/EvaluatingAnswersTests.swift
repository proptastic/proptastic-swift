import Foundation
import Testing

@testable import Proptastic

/// Whether a person asks to measure, when the searches look further.
private let measuring =
  ProcessInfo.processInfo.environment["PROPTASTIC_CHALLENGE_SEEDS"] != nil

/// How the bug planted for `task` isn't the paper's: the printed answer passes, or something
/// smaller fails; nil where it is.
private func difference<Program: Benchmark>(
  _ program: Program, _ task: PlantedBug<Program.Input>, _ known: Program.Known
) -> String? {
  guard let printed = task.printed else { return nil }
  let name = "\(task.name): \(printed)"
  if program.holds(task, printed) { return "\(name) passes" }
  let most = program.size(printed)
  guard let smallest = program.smallest(task, upTo: most, known).first else {
    return "\(name) isn't found"
  }
  return program.size(smallest) < most ? "\(name) isn't the smallest: \(smallest)" : nil
}

/// Whether `program` keeps every property its tasks name with no bug planted, on every input up to
/// `most` in size, so a failure is its bug's.
private func isSound(_ program: some Benchmark, upTo most: Int) throws -> Bool {
  func isSound<Program: Benchmark>(_ program: Program) throws -> Bool {
    let known = Program.Known()
    return try program.tasks().allSatisfy { task in
      program.smallest(task.sound, upTo: most, known).isEmpty
    }
  }
  return try isSound(program)
}

/// That the bugs are the paper's, and the answers the smallest failures there are.
@Suite struct EvaluatingAnswersTests {
  @Test func theSearchTreesBugsAreThePapers() throws {
    let program = TreeProgram.searchTrees
    let (tasks, trees) = (try program.tasks(), TreeShelf())
    #expect(tasks.count == 53)
    #expect(tasks.compactMap { task in difference(program, task, trees) } == [])
  }

  /// One printed answer can't fail: it deletes a key the tree doesn't have, which changes nothing,
  /// then says two inserts of one entry into one tree differ. No bug in `insert` alone does that.
  @Test func theRedBlackTreesBugsAreThePapers() throws {
    let program = TreeProgram.redBlackTrees
    let (tasks, trees) = (try program.tasks(), TreeShelf())
    #expect(tasks.count == 58)
    #expect(tasks.compactMap(\.printed).count == 34)
    let cantFail = "InsertDelete no_balance_insert_2: ((T (B) (E) 0 0 (E)),1,1,0) passes"
    #expect(tasks.compactMap { task in difference(program, task, trees) } == [cantFail])
  }

  /// How large the inputs are that are looked through for a failure smaller than ours: past the
  /// most a person's asking to measure does, a search takes minutes.
  private let mostSearched = measuring ? 18 : 11

  @Test func theAnswersWeFoundFailAndNothingSmallerDoes() throws {
    let program = TreeProgram.redBlackTrees
    let trees = TreeShelf(zeroes: true)
    var unknown: [String] = []
    for task in try program.tasks() where task.printed == nil {
      let ours = try program.ours(task)
      #expect(ours.allSatisfy { input in program.fails(task, input) }, "\(task.name)")
      let least = ours.first.map(program.size) ?? .max
      #expect(ours.allSatisfy { input in program.size(input) == least }, "\(task.name)")
      let found = program.smallest(task, upTo: mostSearched, trees)
      #expect(found.isEmpty == (least > mostSearched), "\(task.name): \(found)")
      #expect(found.filter { input in !ours.contains(input) } == [], "\(task.name)")
      if ours.isEmpty { unknown.append(task.name) }
    }
    // Its smallest failure is past size 38: this bug shows only where the join is under others.
    #expect(unknown == ["DeleteValid miscolor_join_1"])
  }

  @Test func theProgramsWithNoBugNeverFail() throws {
    #expect(try isSound(TreeProgram.searchTrees, upTo: 5))
    #expect(try isSound(TreeProgram.redBlackTrees, upTo: 5))
    #expect(try isSound(LambdaCalculus(), upTo: 8))
    #expect(try isSound(SystemF(), upTo: 6))
  }

  @Test func theLambdaCalculussBugsAreThePapers() throws {
    let program = LambdaCalculus()
    let (tasks, terms) = (try program.tasks(), LambdaShelf())
    #expect(tasks.count == 20)
    #expect(tasks.compactMap { task in difference(program, task, terms) } == [])
  }

  @Test func aWellTypedDrawAlwaysHasAType() {
    for seed in 0..<1_000 as Range<UInt64> {
      let term = Source.random(seed).draw(LambdaDraws.terms(.valid))
      #expect(term.type() != nil, "\(term)")
    }
  }

  /// So a miss is the shrinker's or the order of the choices, not a failure that can't be drawn.
  @Test func theLambdaCalculussAnswersCanBeDrawnBothWays() throws {
    for task in try LambdaCalculus().tasks() {
      let printed = try #require(task.printed)
      for way in TermWay.allCases {
        #expect(LambdaDraws.choices(way, of: printed) != nil, "\(way) \(task.name)")
      }
    }
  }

  /// How large the terms are that are looked through for a failure smaller than the paper's, or
  /// one tied with it that we don't list, every day and measuring: there are 8 million of size 10,
  /// the largest answers', which took a search outside this suite.
  private let largestTerm = measuring ? 9 : 6

  @Test func systemFsBugsAreThePapers() throws {
    let program = SystemF()
    let (tasks, terms) = (try program.tasks(), SystemFShelf())
    #expect(tasks.count == 36)
    for task in tasks {
      let tied = try program.ours(task)
      #expect(tied.first == task.printed)
      #expect(tied.allSatisfy { term in program.fails(task, term) }, "\(task.name)")
      let least = try #require(tied.first).size
      #expect(tied.allSatisfy { term in term.size == least }, "\(task.name)")
      let found = program.smallest(task, upTo: largestTerm, terms)
      #expect(found.isEmpty == (least > largestTerm), "\(task.name): \(found)")
      #expect(found.allSatisfy(tied.contains), "\(found)")
      #expect(found.isEmpty || found.count == tied.count, "\(task.name)")
    }
  }

  @Test func aWellTypedDrawOfSystemFAlwaysHasAType() {
    for seed in 0..<1_000 as Range<UInt64> {
      let term = Source.random(seed).draw(SystemFDraws.terms(.valid))
      #expect(SystemFScope().type(of: term) != nil, "\(term)")
    }
  }

  /// Two bugs' answers are six levels deep, where a type that holds itself is drawn five.
  @Test func allButTwoOfSystemFsAnswersCanBeDrawnBothWays() throws {
    let tasks = try SystemF().tasks()
    let cant = { (way: TermWay) in
      try tasks.filter { task in
        SystemFDraws.choices(way, of: try #require(task.printed)) == nil
      }.map(\.bug)
    }
    let deep = ["tsubst_all_no_tshift", "subst_typ_tabs_no_shift"]
    #expect(try cant(.any) == deep + deep)
    #expect(try cant(.valid) == [])
  }
}
