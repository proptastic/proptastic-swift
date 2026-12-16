import Foundation
import Testing

@testable import Proptastic

/// The key of the only property in `package`'s manifest.
private func key(in package: Package) throws -> String {
  try #require(package.manifest?.only).key
}

@Suite struct ExamplesAndIDTests {
  @Test func eachOfTheExamplesRunsInOrderBeforeTheTries() async throws {
    let tried = Seen()
    let issues = await reported { reporting in
      await forAll(Digits()).examples([3, 5, 7]).example(1).tries(2).seed(0x5eed)
        .allow("nondeterministic", "it counts its tries")
        .check(reporting: reporting) { digit in tried.add("\(digit)") }
    }
    #expect(issues.isEmpty)
    #expect(tried.all.prefix(4) == ["3", "5", "7", "1"] && tried.all.count == 6)
  }

  @Test func aFailingOneOfTheExamplesIsNamedByItsPlaceAndItsVia() async throws {
    let issues = await reported { reporting in
      await forAll(Digits(), Digits()).examples([(1, 2), (3, 4)]).via("issue 9")
        .check(reporting: reporting) { first, second in #expect(first + second < 7) }
    }
    let header = "aFailingOneOfTheExamplesIsNamedByItsPlaceAndItsVia() failed on example 2 of 2"
    #expect(try #require(issues.only).contains(header + " (via \"issue 9\")\n"))
  }

  @Test func anIDKeysTheCorpusNotTheTest() async throws {
    let package = try Package()
    let recording = ["PROPTASTIC_CORPUS_RECORD": "true", "PROPTASTIC_REPLAY": "false"]
    _ = await reported { reporting in
      await forAll(Digits()).id("digits.stay-small_2").seed(0x5eed).check(
        reporting: reporting, keeping: package.origin, launch: Launch(environment: recording)
      ) { digit in #expect(digit < 5) }
    }
    #expect(try key(in: package) == "id.digits.stay-small_2")
    let entry = try #require(package.entries.only)
    let described = entry.deletingLastPathComponent().appendingPathComponent("property.txt")
    #expect(contents(described)?.hasPrefix("key=id.digits.stay-small_2\n") == true)
  }

  @Test func withoutAnIDTheCorpusIsKeyedOnTheTest() async throws {
    let package = try Package()
    _ = await reported { reporting in
      await forAll(Digits()).tries(1).check(reporting: reporting, keeping: package.origin) { _ in }
    }
    let test = "ProptasticTests.ExamplesAndIDTests/withoutAnIDTheCorpusIsKeyedOnTheTest()"
    #expect(try key(in: package) == test)
  }

  @Test func anIDThatIsntOneIsRefused() async throws {
    for name in ["", "two words", "slash/ed", "é"] {
      let tried = Seen()
      let issues = await reported { reporting in
        await forAll(Digits()).id(name).check(reporting: reporting) { digit in
          tried.add("\(digit)")
        }
      }
      #expect(
        try #require(issues.only) == "proptastic: .id(\(Escaping.quoted(name))) isn't an id, "
          + "which is letters, digits, '.', '_' and '-', as a directory's name is")
      #expect(tried.all.isEmpty)
    }
    let first = await reported { reporting in
      await forAll(Digits()).id("a b").via("x").check(reporting: reporting) { _ in }
    }
    #expect(try #require(first.only).hasPrefix("proptastic: .id(\"a b\")"))
  }

  @Test func stepsAndThreadsTakeAnIDToo() async throws {
    let stateful = try Package()
    _ = await reported { reporting in
      await forAll(purse()).id("purse").tries(1).check(
        reporting: reporting, keeping: stateful.origin)
    }
    #expect(try key(in: stateful) == "id.purse")
    let threads = [
      forAll(tallies()).id("tally").threads(2), forAll(tallies()).threads(2).id("tally"),
    ]
    for threaded in threads {
      let package = try Package()
      _ = await reported { reporting in
        await threaded.tries(1).check(reporting: reporting, keeping: package.origin)
      }
      #expect(try key(in: package) == "id.tally")
    }
    let refusals = await reported { reporting in
      await forAll(purse()).id("a b").check(reporting: reporting, keeping: nil, launch: [:])
      await forAll(tallies()).id("a b").threads(2).check(reporting: reporting)
      await forAll(tallies()).threads(2).id("a b").check(reporting: reporting)
    }
    let refused = refusals.filter { said in said.hasPrefix("proptastic: .id(\"a b\") isn't an id") }
    #expect(refusals.count == 3 && refused.count == 3)
  }
}
