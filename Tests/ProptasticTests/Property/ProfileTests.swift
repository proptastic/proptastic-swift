import Foundation
import Testing

@testable import Proptastic

/// `PROPTASTIC_PROFILE` on a run: what it tries, what it keeps, and what its files say.
@Suite struct ProfileTests {
  /// What `property` reports, checked in `package` under `environment`.
  func checked(
    _ property: Property<UInt64>, in package: Package, _ environment: [String: String],
    _ body: @escaping (UInt64) throws -> Void
  ) async -> [String] {
    await reported { reporting in
      await property.check(
        reporting: reporting, keeping: package.origin, launch: Launch(environment: environment),
        body)
    }
  }

  /// A corpus of three entries, 1, 2 and 3, for the test named `test` in `package`.
  func threeEntries(in package: Package, for test: String) throws {
    let corpus = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.ProfileTests/\(test)", shape: "ProptasticTests.Digits")
    for text in ["1/9", "2/9", "3/9"] { try corpus.add(try choices(text), input: text) }
  }

  @Test func prRunsEveryCorpusEntryThenThePropertysTries() async throws {
    let package = try Package()
    try threeEntries(in: package, for: "prRunsEveryCorpusEntryThenThePropertysTries()")
    let tried = Seen()
    let pr = ["PROPTASTIC_PROFILE": "pr"]
    _ = await checked(
      forAll(Digits()).tries(2).allow("nondeterministic", "it counts its tries"), in: package, pr
    ) { digit in tried.add("\(digit)") }
    #expect(tried.all.count == 5)
    #expect(Array(tried.all.prefix(3)) == ["1", "2", "3"])
    let event = try package.event()
    #expect(event["profile"] as? String == "pr")
    #expect(event["tries"] as? Int == 5)
    #expect(event["corpus"] as? Int == 3)
    let line = try #require(package.manifest?.only)
    #expect(line.profile == "pr")
    #expect(line.tries == 2)
  }

  @Test func prTakesTheTriesSettingAfterTheCorpus() async throws {
    let package = try Package()
    try threeEntries(in: package, for: "prTakesTheTriesSettingAfterTheCorpus()")
    let tried = Seen()
    let pr = ["PROPTASTIC_PROFILE": "PR", "PROPTASTIC_TRIES": "1"]
    _ = await checked(
      forAll(Digits()).tries(50).allow("nondeterministic", "it counts its tries"), in: package, pr
    ) { digit in
      tried.add("\(digit)")
    }
    #expect(tried.all.count == 4)
  }

  @Test func nightlyMakesTenTimesTheTriesAndRecordsEachFailure() async throws {
    let package = try Package()
    let nightly = ["PROPTASTIC_PROFILE": "nightly", "PROPTASTIC_REPLAY": "false"]
    let tried = Seen()
    _ = await checked(
      forAll(Digits()).seed(1).tries(3).allow("nondeterministic", "it counts its tries"),
      in: package, nightly
    ) { digit in
      tried.add("\(digit)")
    }
    #expect(tried.all.count == 30)
    #expect(try package.event()["profile"] as? String == "nightly")
    #expect(package.manifest?.only?.tries == 30)
    let failing = await checked(forAll(Digits()).seed(0x5eed), in: package, nightly) { digit in
      #expect(digit < 5)
    }
    #expect(failing.count == 1)
    #expect(package.entries.count == 1)
  }

  @Test func localIsTheDefaultAndWritesItsName() async throws {
    let package = try Package()
    _ = await checked(forAll(Digits()).seed(1).tries(4), in: package, [:]) { _ in }
    #expect(try package.event()["profile"] as? String == "local")
    #expect(package.manifest?.only?.profile == "local")
    #expect(package.manifest?.only?.tries == 4)
  }
}
