import Foundation
import Testing

@testable import Proptastic

/// The running test's run from seed 0x5eed, its files kept in `package`, reporting through
/// `reporting`, under `environment`.
func keptRun(
  _ reporting: Reporting, in package: Package, _ environment: [String: String] = [:]
) throws -> Run {
  var run = try seeded(reporting, environment)
  run.kept = Kept(run, at: package.origin, shape: "ProptasticTests.Digits")
  return run
}

/// The digit a try's choices draw, when it's a try of choices.
func digit(of running: Running) -> UInt64? {
  guard case .choices(let choices) = running.trying else { return nil }
  return choices.choices.first?.value ?? 0
}

/// A trap at `A.swift:1`, saying `digit`.
func trapAtA(_ digit: UInt64) -> Fault {
  Fault(message: "A.swift:1: Fatal error: \(digit)", kind: .trapped(at: "A.swift:1"))
}

/// Children in which a digit of 5 or more traps at `A.swift:1`, as does any example.
func trappingFrom5() -> Children {
  Children(at: "SumTests/SumTests.swift:12") { running in
    if case .example = running.trying { return trapAtA(99) }
    guard let digit = digit(of: running), digit >= 5 else { return nil }
    return trapAtA(digit)
  }
}

/// The replay token of the `digits` the running test's property drew.
func replayToken(_ digits: [UInt64]) throws -> Token {
  try #require(Token(of: try runningID(), Choices(under(9, digits)), tzdb: nil))
}

@Suite struct ReplayTests {
  /// The index of the first random try from seed 0x5eed in the running test that draws 5 or more.
  func firstFrom5() async throws -> Int {
    let digits = Seen()
    _ = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).tries(30).check(reporting: reporting) { digit in
        digits.add("\(digit)")
      }
    }
    return try #require(digits.all.firstIndex { digit in Int(digit) ?? 0 >= 5 })
  }

  @Test func aRandomTryThatCrashedIsReplayedFromItsSeedAndShrunkInChildren() async throws {
    let package = try Package()
    let index = try await firstFrom5()
    let children = trappingFrom5()
    var replayed = false
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: package) else { return }
      replayed = await forAll(Digits()).reportedCrash(
        .random(seed: Seed(0x5eed), index: index), run, children)
    }
    #expect(replayed)
    #expect(children.started > 2)
    #expect(
      try #require(reports.only) == """
        A.swift:1: Fatal error: 5

        aRandomTryThatCrashedIsReplayedFromItsSeedAndShrunkInChildren() crashed on try \
        \(index + 1) (seed 0x5eed), shrunk in \(children.started) child processes
          shrunk counterexample: 5
                         pin it: .example(5 as UInt64)
        """)
    try savedAndKeptAsACrash(in: package)
    #expect(try package.event()["tries"] as? Int == index + 1)
  }

  /// That the counterexample `package` holds is a 5, its event written, kept as the next run's
  /// crash.
  func savedAndKeptAsACrash(in package: Package) throws {
    #expect(try #require(package.saved.only).hasSuffix("seed=24301\nchoices=5/9\n"))
    let kept = try #require(try keptRun(Reporting { _ in }, in: package).kept)
    #expect(contents(kept.running)?.hasSuffix("\nchoices=5/9\ncrashed\n") == true)
    #expect(kept.crashed()?.trying == .choices(try choices("5/9")))
    #expect(try package.event()["reason"] as? String == "property-failed")
  }

  @Test func anExampleThatCrashedIsReplayedAndNeverShrunk() async throws {
    let package = try Package()
    let children = trappingFrom5()
    var replayed = false
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: package) else { return }
      replayed = await forAll(Digits()).example(3).example(7).reportedCrash(
        .example(2), run, children)
    }
    #expect(replayed)
    #expect(
      try #require(reports.only) == """
        A.swift:1: Fatal error: 99

        anExampleThatCrashedIsReplayedAndNeverShrunk() crashed on example 2 of 2, replayed in \
        1 child process
          counterexample: 7
        """)
    #expect(try package.event()["example"] as? Int == 2)
  }

  @Test func anInputThatCrashedIsReplayedAsItsLastRunTriedIt() async throws {
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: Package(), ["PROPTASTIC_SHRINK": "false"])
      else { return }
      _ = await forAll(Digits()).reportedCrash(
        .choices(Choices(under(9, [7]))), run, trappingFrom5())
    }
    #expect(
      try #require(reports.only) == """
        A.swift:1: Fatal error: 7

        anInputThatCrashedIsReplayedAsItsLastRunTriedIt() crashed on the input its last run \
        tried, replayed in 1 child process
          counterexample: 7
                  pin it: .example(7 as UInt64)
                  replay: PROPTASTIC_REPLAY=\(try replayToken([7]))
        """)
  }

  /// A crash's input is drawn again in the parent from the choices a child tried, so its event
  /// keeps every whole number in decimal, as any failure's does (decision 188).
  @Test func aCrashsEventKeepsItsNumbersInDecimal() async throws {
    let package = try Package()
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: package, ["PROPTASTIC_SHRINK": "false"])
      else { return }
      _ = await forAll(Digits().map { digit in UInt64.max - digit }).reportedCrash(
        .choices(Choices(under(9, [7]))), run, trappingFrom5())
    }
    #expect(
      try #require(reports.only).hasSuffix(
        "  counterexample: UInt64.max - 7\n          pin it: .example(UInt64.max - 7)\n"
          + "          replay: PROPTASTIC_REPLAY=\(try replayToken([7]))"))
    let counterexample = try #require(try package.event()["counterexample"] as? [String: Any])
    #expect(counterexample["text"] as? String == "UInt64.max - 7")
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.map { $0["text"] as? String } == ["18446744073709551608"])
  }

  @Test func aSearchedTryThatCrashedIsReplayedAsTheSearchsTryFromItsSeed() async throws {
    let package = try Package()
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: package, ["PROPTASTIC_SHRINK": "false"])
      else { return }
      let trying = Trying.searched(
        seed: Seed(0x1282c5cd2debcee8), number: 2_400, choices: Choices(under(9, [7])))
      _ = await forAll(Digits()).reportedCrash(trying, run, trappingFrom5())
    }
    #expect(
      try #require(reports.only) == """
        A.swift:1: Fatal error: 7

        aSearchedTryThatCrashedIsReplayedAsTheSearchsTryFromItsSeed() crashed on try 2,400 of a \
        search (seed 0x1282c5cd2debcee8), replayed in 1 child process
          counterexample: 7
                  pin it: .example(7 as UInt64)
                  replay: PROPTASTIC_REPLAY=\(try replayToken([7]))
        """)
    let event = try package.event()
    #expect(event["tries"] as? Int == 2_400)
    #expect(event["seed"] as? String == "0x1282c5cd2debcee8")
  }

  /// A search's crash is new once, and known when the corpus held its input (decision 199).
  @Test func aSearchedCrashSaysWhenItsInputWasInTheCorpus() async throws {
    let package = try Package()
    let recording = ["PROPTASTIC_SHRINK": "false", "PROPTASTIC_CORPUS_RECORD": "true"]
    for (digit, known, kept) in [(UInt64(7), false, 1), (7, true, 1), (8, false, 2)] {
      let crashed = Trying.searched(
        seed: Seed(0x1), number: 3, choices: Choices(under(9, [digit])))
      _ = await reported { reporting in
        guard let run = try? keptRun(reporting, in: package, recording) else { return }
        _ = await forAll(Digits()).reportedCrash(crashed, run, trappingFrom5())
      }
      #expect(try package.event()["fromCorpus"] as? Bool == known)
      #expect(package.entries.count == kept)
    }
  }

  @Test(arguments: [
    Trying.example(1), .random(seed: Seed(0x5eed), index: 0), .choices(Choices(under(9, [3]))),
    .searched(seed: Seed(0x1), number: 3, choices: Choices(under(9, [3]))),
  ])
  func aCrashThatDoesntHappenAgainIsForgottenAndTheRunGoesOn(trying: Trying) async throws {
    let package = try Package()
    let quiet = Children(at: "SumTests/SumTests.swift:12") { _ in nil }
    var replayed = true
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: package) else { return }
      run.kept?.keep(crashed: trying)
      replayed = await forAll(Digits()).example(1).reportedCrash(trying, run, quiet)
    }
    #expect(!replayed && reports.isEmpty && quiet.started == 1)
    let kept = try #require(try keptRun(Reporting { _ in }, in: package).kept)
    #expect(!FileManager.default.fileExists(atPath: kept.running.path))
  }

  @Test func anExampleNoLongerPinnedIsForgottenWithoutAChild() async throws {
    let children = trappingFrom5()
    var replayed = true
    _ = await reported { reporting in
      guard let run = try? keptRun(reporting, in: Package()) else { return }
      replayed = await forAll(Digits()).example(1).reportedCrash(.example(2), run, children)
      replayed =
        await forAll(Digits()).example(1).reportedCrash(.example(0), run, children) || replayed
    }
    #expect(!replayed && children.started == 0)
  }

  @Test func aCandidateThatTrapsElsewhereIsntKept() async throws {
    let children = Children(at: "SumTests/SumTests.swift:12") { running in
      guard let digit = digit(of: running), digit >= 5 else { return nil }
      return digit >= 7 ? trapAtA(digit) : Fault(message: "B", kind: .trapped(at: "B.swift:2"))
    }
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: Package()) else { return }
      _ = await forAll(Digits()).reportedCrash(.choices(Choices(under(9, [9]))), run, children)
    }
    #expect(shownIn(reports.only) == "7")
  }

  @Test(arguments: [nil, Fault(message: "B", kind: .trapped(at: "B.swift:2"))])
  func aShrunkInputThatDoesntTrapSoAgainIsDroppedForTheOneFound(again: Fault?) async throws {
    let fives = Calls()
    let children = Children(at: "SumTests/SumTests.swift:12") { running in
      guard let digit = digit(of: running), digit >= 5 else { return nil }
      return digit == 5 && fives.next() > 0 ? again : trapAtA(digit)
    }
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: Package()) else { return }
      _ = await forAll(Digits()).reportedCrash(.choices(Choices(under(9, [8]))), run, children)
    }
    let report = try #require(reports.only)
    #expect(report.hasPrefix("A.swift:1: Fatal error: 8\n"))
    #expect(
      report.hasSuffix(
        ", replayed in \(children.started) child processes\n  counterexample: 8\n"
          + "          pin it: .example(8 as UInt64)\n"
          + "          replay: PROPTASTIC_REPLAY=\(try replayToken([8]))"))
  }

  @Test(arguments: ["rejected", "refused"])
  func aCandidateWhoseDrawIsRejectedOrRefusedIsntRunInAChild(by: String) async throws {
    let refused = integers(UInt64.self).atLeast(1).atMost(0)
    let domain: Made<UInt64> =
      by == "rejected"
      ? domain { source in
        let digit = source.draw(Digits())
        if digit < 3 { source.reject(by: "a test") }
        return digit
      }
      // The refused draw takes one choice, as many as the digit after a kept one.
      : domain { source in
        let digit = source.draw(Digits())
        return digit < 3 ? source.draw(refused) : digit + 0 * source.draw(Digits())
      }
    let children = Children(at: "SumTests/SumTests.swift:12") { _ in trapAtA(0) }
    let start = Choices(by == "rejected" ? under(9, [7]) : under(9, [7, 0]))
    let reports = await reported { reporting in
      guard let run = try? keptRun(reporting, in: Package()) else { return }
      _ = await forAll(domain).reportedCrash(.choices(start), run, children)
    }
    #expect(shownIn(reports.only) == "3")
  }

  @Test func theLineAHandlerSaysNamesThePropertyItsSeedAndItsRerunLine() throws {
    var plain = try seeded(Reporting { _ in })
    plain.launch = Launch(environment: [:], arguments: ["--testing-library", "swift-testing"])
    #expect(
      plain.crashLine == """
        proptastic: theLineAHandlerSaysNamesThePropertyItsSeedAndItsRerunLine() crashed (seed \
        0x5eed); its next run replays the crashing try in child processes and shrinks it
          rerun: PROPTASTIC_SEED=0x5eed swift test --filter \
        'ProptasticTests.ReplayTests/theLineAHandlerSaysNamesThePropertyItsSeedAndItsRerunLine\\('

        """)
    var tried = plain
    tried.launch.environment = ["PROPTASTIC_TRIES": "20"]
    #expect(
      tried.crashLine.contains("rerun: PROPTASTIC_SEED=0x5eed PROPTASTIC_TRIES=20 swift test"))
  }

  @Test func whereTheHostCantBeToldTheLineHasNoRerun() throws {
    let unknown = try seeded(Reporting { _ in })
    #expect(
      unknown.crashLine == """
        proptastic: whereTheHostCantBeToldTheLineHasNoRerun() crashed (seed 0x5eed); its next run \
        replays the crashing try in child processes and shrinks it

        """)
  }
}

@Suite struct CrashFileTests {
  @Test func onlyACrashedTryIsReplayedNotOneThatWasRunningBesideIt() throws {
    let package = try Package()
    let kept = try #require(try keptRun(Reporting { _ in }, in: package).kept)
    #expect(kept.crashed() == nil)
    try written(Running(at: kept.at, trying: .example(1)).text, to: kept.running)
    #expect(kept.crashed() == nil)
    kept.keep(crashed: .example(1))
    #expect(
      kept.crashed()
        == Running(at: "SumTests/SumTests.swift:12", trying: .example(1), crashed: true))
    kept.forgetCrash()
    #expect(kept.crashed() == nil)
  }

  @Test func withReplayOffNoTryIsWatchedOrReplayed() throws {
    let package = try Package()
    let kept = try #require(
      try keptRun(Reporting { _ in }, in: package, ["PROPTASTIC_REPLAY": "false"]).kept)
    kept.keep(crashed: .example(1))
    #expect(kept.crashed() == nil)
    #expect(kept.watch(saying: "") == nil)
  }

  @Test func eachPropertyOfATestHasARunningFileOfItsOwn() throws {
    let package = try Package()
    let run = try keptRun(Reporting { _ in }, in: package)
    var elsewhere = package.origin
    elsewhere.line = 20
    let other = Kept(run, at: elsewhere, shape: "")
    #expect(try #require(run.kept).running != other.running)
    #expect(
      other.at == "SumTests/SumTests.swift:20" && run.kept?.at == "SumTests/SumTests.swift:12")
    #expect(other.child.lastPathComponent.hasSuffix(".child"))
  }

  @Test func aPassingRunsFileGoesAndAFailingRunsToo() async throws {
    let package = try Package()
    let kept = try #require(try keptRun(Reporting { _ in }, in: package).kept)
    let property = forAll(Digits()).seed(0x5eed)
    _ = await reported { reporting in
      await property.check(reporting: reporting, keeping: package.origin) { _ in }
    }
    #expect(!FileManager.default.fileExists(atPath: kept.running.path))
    _ = await reported { reporting in
      await property.check(reporting: reporting, keeping: package.origin) { digit in
        #expect(digit < 5)
      }
    }
    #expect(!FileManager.default.fileExists(atPath: kept.running.path))
  }

  @Test func eachTryIsWrittenBeforeItRuns() async throws {
    let package = try Package()
    let kept = try #require(try keptRun(Reporting { _ in }, in: package).kept)
    let seen = Seen()
    let calls = Calls()
    _ = await reported { reporting in
      await forAll(Digits()).example(4).seed(0x5eed).tries(2).allow(
        "nondeterministic", "it counts its tries"
      ).check(
        reporting: reporting, keeping: package.origin
      ) { _ in
        seen.add(contents(kept.running) ?? "none")
        try assume(calls.next() != 1)
      }
    }
    // The first random try is discarded, and counts among the tries the index says.
    let at = "at=SumTests/SumTests.swift:12\n"
    let random = (0...2).map { index in at + "seed=0x5eed\ntry=\(index)\n" }
    #expect(seen.all == [at + "example=1\n"] + random)
  }
}

@Suite struct ChildTests {
  /// What `property`'s check runs as a child told to run `running`, from a file of its own.
  func ranAsChild(_ property: Property<UInt64>, _ running: Running?) async throws -> [String] {
    let package = try Package()
    let file = package.root.appendingPathComponent("child.txt")
    if let running { try written(running.text, to: file) }
    let seen = Seen()
    let reports = await reported { reporting in
      await property.check(
        reporting: reporting, keeping: package.origin,
        launch: [Children.variable: file.path]
      ) { digit in
        seen.add("\(digit)")
        throw Broke()
      }
    }
    #expect(reports.isEmpty)
    #expect(package.manifest == nil && package.events.isEmpty)
    return seen.all
  }

  @Test func aChildRunsTheTryItsToldAloneAndQuietly() async throws {
    let at = "SumTests/SumTests.swift:12"
    let property = forAll(Digits()).example(3).example(4)
    #expect(
      try await ranAsChild(property, Running(at: at, trying: .choices(choices("7/9")))) == ["7"])
    #expect(try await ranAsChild(property, Running(at: at, trying: .example(2))) == ["4"])
    let searched = Trying.searched(seed: Seed(0x1), number: 9, choices: try choices("8/9"))
    #expect(try await ranAsChild(property, Running(at: at, trying: searched)) == ["8"])
  }

  @Test func aChildLeavesNoCoreDump() async throws {
    _ = try await ranAsChild(forAll(Digits()), nil)
    var limit = rlimit()
    #if canImport(Glibc)
      getrlimit(Int32(RLIMIT_CORE.rawValue), &limit)
    #else
      getrlimit(RLIMIT_CORE, &limit)
    #endif
    #expect(limit.rlim_cur == 0)
  }

  @Test(arguments: [
    Running(at: "SumTests/SumTests.swift:13", trying: .example(1)),
    Running(at: "SumTests/SumTests.swift:12", trying: .example(3)),
    Running(at: "SumTests/SumTests.swift:12", trying: .example(0)),
    Running(at: "SumTests/SumTests.swift:12", trying: .random(seed: Seed(1), index: 0)), nil,
  ])
  func aChildRunsNothingButAThisPropertysTryItCanFind(running: Running?) async throws {
    #expect(try await ranAsChild(forAll(Digits()).example(3).example(4), running).isEmpty)
  }
}

@Suite struct ChildWithoutFilesTests {
  @Test func aPropertyThatKeepsNoFilesRunsNothingAsAChild() async throws {
    let file = scratch().appendingPathComponent("child.txt")
    try written(Running(at: "", trying: .example(1)).text, to: file)
    let seen = Seen()
    _ = await reported { reporting in
      await forAll(Digits()).example(1).check(
        reporting: reporting, launch: [Children.variable: file.path]
      ) { digit in seen.add("\(digit)") }
    }
    #expect(seen.all.isEmpty)
  }
}
