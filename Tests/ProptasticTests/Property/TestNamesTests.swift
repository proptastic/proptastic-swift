import Foundation
import Testing

@testable import Proptastic

/// What `property` reports, checked in `package`.
func checked(
  _ property: Property<UInt64>, in package: Package, _ body: @escaping (UInt64) throws -> Void
) async -> [String] {
  await reported { reporting in
    await property.check(reporting: reporting, keeping: package.origin, launch: [:], body)
  }
}

/// A property's names (decision 180, the `testNames` binding, E36): events name it from its
/// outermost suite, and a failure shows its display name after its own; its id, its stream's key
/// and its files' names are as they were.
@Suite struct TestNamesTests {
  @Suite struct Inner {
    /// A failing property in a nested suite, with its package and its event.
    func failedHere() async throws -> (package: Package, event: [String: Any]) {
      let package = try Package()
      _ = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in #expect(digit < 5) }
      return (package, try package.event())
    }

    @Test func keepsSizeDeep() async throws {
      let (package, event) = try await failedHere()
      #expect(event["property"] as? String == "TestNamesTests.Inner/keepsSizeDeep()")
      #expect(event["displayName"] == nil)
      let line = try #require(package.manifest?.only)
      let id = "ProptasticTests.TestNamesTests/Inner/keepsSizeDeep()"
      #expect(line.id == id)
      #expect(line.class == "ProptasticTests.TestNamesTests/Inner")
      #expect(line.method == "keepsSizeDeep()")
      #expect(line.signature == "keepsSizeDeep()")
      #expect(line.key == id)
      #expect(line.displayName == nil)
      #expect(FileManager.default.fileExists(atPath: Event.file(in: package.dir, of: id).path))
      #expect(
        FileManager.default.fileExists(atPath: Counterexample.file(in: package.dir, of: id).path))
    }

    @Test func theStreamAndTheCorpusAreKeyedAsBefore() throws {
      let run = try #require(
        Run.starting(Run.Asked(), in: .current, launch: [:], reporting: Reporting { _ in }))
      #expect(run.name == "theStreamAndTheCorpusAreKeyedAsBefore()")
      let kept = Kept(run, at: try Package().origin, shape: "ProptasticTests.Digits")
      let id = "ProptasticTests.TestNamesTests/Inner/theStreamAndTheCorpusAreKeyedAsBefore()"
      #expect(kept.line.id == id)
      #expect(kept.corpus?.key == id)
      #expect(kept.stamp.property == "TestNamesTests.Inner/theStreamAndTheCorpusAreKeyedAsBefore()")
    }

    @Test("sorting keeps every element") func keepsSizeNamed() async throws {
      let (package, event) = try await failedHere()
      #expect(event["property"] as? String == "TestNamesTests.Inner/keepsSizeNamed()")
      #expect(event["displayName"] as? String == "sorting keeps every element")
      let tries = try #require(event["tries"] as? Int)
      let rendered = try #require(event["rendered"] as? String)
      #expect(
        rendered.split(separator: "\n").first
          == """
          keepsSizeNamed() ("sorting keeps every element") failed after \
          \(counted(tries, "try", "tries")) (seed 0x5eed)
          """)
      let line = try #require(package.manifest?.only)
      #expect(line.id == "ProptasticTests.TestNamesTests/Inner/keepsSizeNamed()")
      #expect(line.method == "keepsSizeNamed()")
      #expect(line.displayName == "sorting keeps every element")
    }
  }

  @Test("a \"quoted\"\tname") func aDisplayNameIsQuotedAndEscapedAsASwiftString() throws {
    let tested = try #require(Tested.current)
    #expect(tested.name == "aDisplayNameIsQuotedAndEscapedAsASwiftString()")
    #expect(
      tested.shown == #"aDisplayNameIsQuotedAndEscapedAsASwiftString() ("a \"quoted\"\tname")"#)
    #expect(tested.property == "TestNamesTests/aDisplayNameIsQuotedAndEscapedAsASwiftString()")
  }

  @Test func aTestWithNoDisplayNameIsShownByItsName() throws {
    let tested = try #require(Tested.current)
    #expect(tested.displayName == nil)
    #expect(tested.shown == "aTestWithNoDisplayNameIsShownByItsName()")
  }

  @Test func aTestInNoSuiteIsNamedAlone() throws {
    var test = Tested.Identity(try #require(Test.current).id)
    test.nameComponents = ["free()"]
    let free = Tested(name: "free()", id: test, test: nil, displayName: nil)
    #expect(free.property == "free()")
  }

  @Test func anXCTestMethodIsNamedFromItsOutermostClassWithNoDisplayName() {
    let nested = Tested(case: "Inner.testKeepsSizeXC", of: "Module.XCOuter.XCInner")
    #expect(nested.property == "XCOuter.XCInner/testKeepsSizeXC")
    #expect(nested.displayName == nil)
    #expect(nested.shown == "testKeepsSizeXC")
    #expect(method("SortTests.testSortKeepsSize").property == "SortTests/testSortKeepsSize")
  }
}

/// A test's name a line starts with, its display name among it (decision 180).
@Suite struct NamedLineTests {
  @Test(arguments: [
    ("sort() failed after 2 tries", "sort()", "failed after 2 tries"),
    (#"sort() ("sorting") failed after 2 tries"#, #"sort() ("sorting")"#, "failed after 2 tries"),
    (#"sort() ("it failed \") once") failed"#, #"sort() ("it failed \") once")"#, "failed"),
    (#"sort() ("a \\") failed"#, #"sort() ("a \\")"#, "failed"),
    (#"sort() ("unended failed"#, "sort()", #"("unended failed"#),
    (#"sort() ("closed"x failed"#, "sort()", #"("closed"x failed"#),
    (#"sort() ("closed")"#, "sort()", #"("closed")"#),
    (#"sort() ab") failed"#, "sort()", #"ab") failed"#),
  ])
  func theNameEndsWhereItsDisplayNameDoes(line: String, name: String, rest: String) throws {
    let named = try #require(Shapes.named(line))
    #expect(String(named.name) == name)
    #expect(String(named.rest) == rest)
  }

  @Test func aLineWithNoNameHasNone() {
    #expect(Shapes.named("sort()") == nil)
    #expect(Shapes.named(" failed") == nil)
  }

  @Test func aHeaderWithADisplayNamePaintsItBoldWithTheName() {
    let header = #"sort() ("it failed") failed after 2 tries (seed 0x1b)"#
    #expect(
      Shapes.header(header)
        == Colour.code(Colour.bold, #"sort() ("it failed")"#) + " "
        + Colour.code(Colour.red, "failed") + " after 2 tries (seed "
        + Colour.code(Colour.cyan, "0x1b") + ")")
  }
}
