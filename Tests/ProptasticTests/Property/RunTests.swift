import Testing

@testable import Proptastic

@Suite struct RunTests {
  func started(_ asked: Run.Asked, _ environment: [String: String] = [:]) -> Run? {
    Run.starting(
      asked, in: .current, launch: Launch(environment: environment), reporting: Reporting { _ in })
  }

  @Test func withNothingSaidItMakes100TriesFromANewSeed() throws {
    let run = try #require(started(Run.Asked()))
    #expect(run.tries == 100)
    #expect(run.name == "withNothingSaidItMakes100TriesFromANewSeed()")
  }

  /// Every case of a parameterised test draws the same stream: the key is the test's name alone,
  /// never the case's arguments (decision 178).
  @Test(arguments: [1, 2, 3])
  func everyCaseKeysItsStreamOnTheNameAlone(argument: Int) throws {
    #expect(
      try #require(started(Run.Asked())).name == "everyCaseKeysItsStreamOnTheNameAlone(argument:)")
  }

  @Test func theEnvironmentsTriesWinOverThePropertys() throws {
    #expect(try #require(started(Run.Asked(tries: 5), ["PROPTASTIC_TRIES": "7"])).tries == 7)
    #expect(try #require(started(Run.Asked(tries: 5))).tries == 5)
  }

  @Test func whatItMakesUnlessItSaysGivesWayToTriesItSays() throws {
    #expect(try #require(started(Run.Asked(byDefault: 2_000))).tries == 2_000)
    #expect(try #require(started(Run.Asked(tries: 5, byDefault: 2_000))).tries == 5)
  }

  @Test func thePropertysSeedWinsOverTheEnvironments() throws {
    let both = started(Run.Asked(seed: Seed(1)), ["PROPTASTIC_SEED": "0x2"])
    #expect(try #require(both).seed == Seed(1))
    #expect(try #require(started(Run.Asked(), ["PROPTASTIC_SEED": "0x2"])).seed == Seed(2))
  }

  @Test func noRunningTestIsSaid() async throws {
    let issues = await reported { reporting in
      #expect(Run.starting(Run.Asked(), in: nil, launch: [:], reporting: reporting) == nil)
    }
    #expect(
      try #require(issues.only)
        == "proptastic: check found no running test: run it inside a Swift Testing @Test or an "
        + "XCTest method")
  }

  @Test func aSettingThatCantBeReadIsSaid() async throws {
    let issues = await reported { reporting in
      let run = Run.starting(
        Run.Asked(), in: .current, launch: ["PROPTASTIC_TRIES": "ten"], reporting: reporting)
      #expect(run == nil)
    }
    #expect(
      try #require(issues.only)
        == "proptastic: PROPTASTIC_TRIES is ten, which isn't a whole number of tries.")
  }

  @Test func oneCheckedTryWasChecked() async throws {
    let issues = await reported { reporting in
      let run = Run.starting(Run.Asked(), in: .current, launch: [:], reporting: reporting)
      run?.giveUp(Count(tried: 1, discards: ["assume": 12]))
    }
    let said = try #require(issues.only)
    #expect(
      said.contains("gave up after 13 tries: assume rejected 92% of them (12), so only 1 was"))
  }

  @Test func anIssuesWordsWinOverWhatWasThrownBesideIt() {
    struct Broken: Error {}
    func outcome(_ body: @escaping () throws -> Void) -> Outcome {
      let tried = Tried(body)
      tried.run()
      return tried.outcome
    }
    #expect(outcome({}) == .passed)
    #expect(outcome({ throw Discarded() }) == .discarded)
    let broken = Fault(message: "Broken()", kind: .thrown(type: String(reflecting: Broken.self)))
    #expect(outcome({ throw Broken() }) == .failed(broken))
  }
}

@Suite struct FailureTextTests {
  @Test(arguments: [(1, "1 try"), (2, "2 tries"), (1000, "1,000 tries"), (0, "0 tries")])
  func triesAreCountedAndGrouped(count: Int, text: String) {
    #expect(counted(count, "try", "tries") == text)
  }

  @Test(arguments: [(0, "0"), (999, "999"), (1234, "1,234"), (1_234_567, "1,234,567")])
  func thousandsAreGrouped(count: Int, text: String) {
    #expect(grouped(count) == text)
  }

  @Test func theMessageComesFirstWithoutItsBlankEnds() {
    #expect(failure("\n  \nexpected 1\nbut 2\n\n", header: "h") == "expected 1\nbut 2\n\nh")
  }

  @Test func noMessageIsTheHeaderAlone() {
    #expect(failure(" \n\t", header: "h") == "h")
    #expect(failure("", header: "h") == "h")
  }
}

@Suite struct GivingUpTests {
  func said(_ count: Count) async throws -> String {
    let issues = await reported { reporting in
      Run.starting(Run.Asked(), in: .current, launch: [:], reporting: reporting)?.giveUp(count)
    }
    return try #require(issues.only)
  }

  /// The cause that discarded the most is named, its own share; of two that discarded as many,
  /// the first by name.
  @Test func theCauseThatDiscardedMostIsNamed() async throws {
    let filtered = try await said(Count(tried: 2, discards: ["assume": 3, "a filter": 5]))
    #expect(filtered.contains("a filter rejected 50% of them (5), so only 2 were checked."))
    let assumed = try await said(Count(tried: 2, discards: ["assume": 5, "a filter": 3]))
    #expect(assumed.contains("assume rejected 50% of them (5)"))
    let tied = try await said(Count(tried: 2, discards: ["assume": 4, "a filter": 4]))
    #expect(tied.contains("a filter rejected 40% of them (4)"))
  }
}
