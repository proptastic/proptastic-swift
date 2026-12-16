import Testing

@testable import Proptastic

/// An XCTest case's method as proptastic names it, from the case's name as XCTest gives it on
/// each platform, in the class `ProptasticTests.SortTests`.
func method(_ caseName: String) -> Tested {
  Tested(case: caseName, of: "ProptasticTests.SortTests")
}

@Suite struct TestedTests {
  @Test func anXCTestCaseIsKeyedOnItsMethodOnEveryPlatform() {
    #expect(Tested.method(of: "-[SortTests testSortKeepsSize]") == "testSortKeepsSize")
    #expect(Tested.method(of: "-[Module.SortTests testSortKeepsSize]") == "testSortKeepsSize")
    #expect(Tested.method(of: "SortTests.testSortKeepsSize") == "testSortKeepsSize")
    #expect(Tested.method(of: "testSortKeepsSize") == "testSortKeepsSize")
  }

  @Test func anXCTestMethodIsNamedInItsClassAndModule() {
    let tested = method("SortTests.testSortKeepsSize")
    #expect(tested.name == "testSortKeepsSize")
    #expect(tested.test == nil)
    #expect(
      tested.id
        == Tested.Identity(
          moduleName: "ProptasticTests", nameComponents: ["SortTests", "testSortKeepsSize"],
          isMethod: true))
    #expect(Kept.identity(of: tested.id).id == "ProptasticTests.SortTests/testSortKeepsSize")
    #expect(Kept.identity(of: tested.id).suites == "ProptasticTests.SortTests")
    let nested = Tested(case: "Inner.testIt", of: "Module.Outer.Inner")
    #expect(nested.id.nameComponents == ["Outer.Inner", "testIt"])
  }

  @Test func underSwiftTestingTheTestIsSwiftTestingsAndNoCaseRuns() throws {
    let tested = try #require(Tested.current)
    #expect(tested.test == Test.current)
    #expect(tested.name == "underSwiftTestingTheTestIsSwiftTestingsAndNoCaseRuns()")
    #expect(tested.id.isMethod == false)
    #expect(Tested.runningCase == nil)
    let place = Origin(fileID: "M/F.swift", filePath: "/p/F.swift", line: 7)
    #expect(recordedOnCase("nothing records this", at: place) == false)
  }

  @Test func underSwiftPMAnXCTestMethodIsFilteredAnchoredAtItsEnd() {
    let line =
      #"PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.SortTests/testSortKeepsSize$'"#
    let linux = ["/w/.build/debug/proptasticPackageTests.xctest"]
    #expect(rerun(method("SortTests.testSortKeepsSize").id, arguments: linux) == line)
    let mac = ["/Applications/Xcode.app/Contents/Developer/usr/bin/xctest", "-XCTest", "x"]
    #expect(rerun(method("-[SortTests testSortKeepsSize]").id, arguments: mac) == line)
    #expect(rerun(method("SortTests.testSortKeepsSize").id, arguments: ["/x/xctests"]) == nil)
    #expect(rerun(method("SortTests.testSortKeepsSize").id, arguments: ["/x/a.xctests"]) == nil)
  }

  @Test func underXcodebuildAnXCTestMethodIsOnlyTestingItsClassAndMethod() {
    let xcode = ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"]
    #expect(
      rerun(method("-[SortTests testSortKeepsSize]").id, xcode, arguments: ["/x/xctest"])
        == "TEST_RUNNER_PROPTASTIC_SEED=0x5eed xcodebuild test … "
        + "-only-testing:'ProptasticTests/SortTests/testSortKeepsSize'")
  }

  @Test func aNestedXCTestClassIsNamedAsXCTestNamesIt() {
    let runtime = "_TtCC15ProptasticTests5Outer5Inner"
    let nested = Tested(case: "-[\(runtime) testIt]", of: "ProptasticTests.Outer.Inner")
    #expect(nested.id.nameComponents == ["Outer.Inner", "testIt"])
    #expect(nested.id.runtimeClass == runtime)
    #expect(Kept.identity(of: nested.id).id == "ProptasticTests.Outer.Inner/testIt")
    let renamed = Tested(case: "-[RenamedOuter testIt]", of: "ProptasticTests.Renamed")
    #expect(renamed.id.runtimeClass == "RenamedOuter")
    let top = Tested(case: "-[ProptasticTests.SortTests testIt]", of: "ProptasticTests.SortTests")
    #expect(top.id.runtimeClass == nil)
    #expect(method("-[SortTests testSortKeepsSize]").id.runtimeClass == nil)
    #expect(Tested(case: "Inner.testIt", of: "Module.Outer.Inner").id.runtimeClass == nil)
    #expect(Tested.printedClass(of: "-[NoMethod]") == nil)
    #expect(Tested.printedClass(of: "SortTests testIt]") == nil)
    #expect(Tested.printedClass(of: "-[SortTests testIt") == nil)
  }

  /// No `swift test --filter` selects a class XCTest names other than `Module.Class` on a Mac, as
  /// XCTest finds it by that name alone: its line runs the bundle with Apple's `xctest` tool.
  @Test func underSwiftPMOnAMacANestedXCTestClassIsRunByItsRuntimeName() {
    let runtime = "_TtCC15ProptasticTests5Outer5Inner"
    let nested = Tested(case: "-[\(runtime) testIt]", of: "ProptasticTests.Outer.Inner").id
    let mac = [
      "/Applications/Xcode.app/Contents/Developer/usr/bin/xctest", "-XCTest",
      "ProptasticTests.Outer.Inner/testIt",
      "/w/.build/arm64-apple-macosx/debug/pPackageTests.xctest",
    ]
    #expect(
      rerun(nested, ["PROPTASTIC_TRIES": "9"], arguments: mac)
        == "PROPTASTIC_SEED=0x5eed PROPTASTIC_TRIES=9 xcrun xctest -XCTest '\(runtime)/testIt' "
        + "'/w/.build/arm64-apple-macosx/debug/pPackageTests.xctest'")
    let unbundled = ["/Applications/Xcode.app/Contents/Developer/usr/bin/xctest", "-XCTest", "x"]
    #expect(
      rerun(nested, arguments: unbundled)
        == "PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.Outer.Inner/testIt$'")
    let linux = Tested(case: "Inner.testIt", of: "ProptasticTests.Outer.Inner").id
    #expect(
      rerun(linux, arguments: ["/w/.build/debug/pPackageTests.xctest"])
        == "PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.Outer.Inner/testIt$'")
  }

  @Test func underXcodebuildANestedXCTestClassIsOnlyTestingByItsRuntimeName() {
    let xcode = ["XCTestConfigurationFilePath": "/x/x.xctestconfiguration"]
    let runtime = "_TtCC15ProptasticTests5Outer5Inner"
    let nested = Tested(case: "-[\(runtime) testIt]", of: "ProptasticTests.Outer.Inner").id
    #expect(
      rerun(nested, xcode, arguments: ["/x/xctest"])
        == "TEST_RUNNER_PROPTASTIC_SEED=0x5eed xcodebuild test … "
        + "-only-testing:'ProptasticTests/\(runtime)/testIt'")
  }

  @Test func aTryUnderwayTakesWhatACaseRecords() {
    #expect(CurrentTry.shared.took("no try runs", at: nil) == false)
    let tried = Tried {}
    CurrentTry.shared.around(tried) {
      #expect(CurrentTry.shared.took("XCTAssertTrue failed", at: "/p/F.swift:3"))
      #expect(CurrentTry.shared.took("XCTFail", at: "/p/F.swift:4"))
    }
    #expect(CurrentTry.shared.took("after it", at: nil) == false)
    let fault = Fault(message: "XCTAssertTrue failed\nXCTFail", kind: .issue(at: "/p/F.swift:3"))
    #expect(tried.outcome == .failed(fault))
  }
}
