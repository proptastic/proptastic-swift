import Foundation
import Testing

@testable import Proptastic

@Suite struct FuzzAreaTests {
  /// A fresh property's area under a package's `.proptastic/fuzz`, not made yet.
  let area = FuzzArea(
    root: scratch().appendingPathComponent(FuzzArea.path), id: "Tests.Reader/aSearch()")

  /// What one search kept, each input from its text, and how many features each first reached.
  func searched(_ kept: [String], _ reached: [Int], found: Bool = false) throws
    -> FuzzArea.Searched
  {
    FuzzArea.Searched(kept: try kept.map(choices), reached: reached, found: found)
  }

  /// The inputs in the area, as their text, in order of their files' names.
  var texts: [String] { area.inputs().map(\.text) }

  /// `texts` in the order their files' names put them.
  func sorted(_ texts: [String]) throws -> [String] {
    try texts.sorted { try FuzzArea.name(of: choices($0)) < FuzzArea.name(of: choices($1)) }
  }

  @Test func aKeptInputIsItsChoicesLineInAFileNamedByTheirHash() throws {
    try area.write(searched(["1/1 7/9", "0/1"], [3, 1]), cap: 10)
    let name = FuzzArea.name(of: try choices("1/1 7/9"))
    // As the other editions name it: the SHA-256 of the text, its first 8 bytes in hex.
    #expect(name == "1e755e5b31454841.txt")
    #expect(contents(area.folder.appendingPathComponent(name)) == "choices=1/1 7/9\n")
    #expect(texts == (try sorted(["1/1 7/9", "0/1"])))
    let home = area.folder.deletingLastPathComponent().deletingLastPathComponent()
    #expect(FileManager.default.fileExists(atPath: home.appendingPathComponent(".gitignore").path))
  }

  @Test func theSameInputKeptTwiceCountsOnceTowardTheCap() throws {
    try area.write(searched(["1/9", "1/9", "2/9"], [5, 4, 1]), cap: 2)
    #expect(texts == (try sorted(["1/9", "2/9"])))
  }

  @Test func aCapOf0KeepsNothingAndMakesNoFolder() throws {
    try area.write(searched(["1/1"], [1]), cap: 0)
    #expect(!FileManager.default.fileExists(atPath: area.folder.path))
    #expect(area.inputs().isEmpty)
    // What's there already stays.
    try area.write(searched(["1/1"], [1]), cap: 1)
    try area.write(searched(["2/9"], [1]), cap: 0)
    #expect(texts == ["1/1"])
  }

  @Test func pastTheCapTheInputsThatReachedTheMostStayThenTheShortestThenTheFirst() throws {
    let kept = ["1/9", "2/9 2/9", "3/9", "4/9", "5/9 5/9"]
    try area.write(searched(kept, [1, 4, 1, 1, 4]), cap: 3)
    #expect(texts == (try sorted(["2/9 2/9", "5/9 5/9", "1/9"])))
  }

  @Test func ofThoseThatReachedAsManyTheShortestStayThenTheFirst() throws {
    try area.write(searched(["2/9 2/9", "3/9", "1/9"], [1, 1, 1]), cap: 1)
    #expect(texts == ["3/9"])
  }

  @Test func anInputWithNoCountOfWhatItReachedComesLast() throws {
    try area.write(searched(["1/9", "2/9"], [0]), cap: 1)
    #expect(texts == ["1/9"])
    try area.write(searched(["3/9", "4/9"], [1]), cap: 1)
    #expect(texts == ["3/9"])
  }

  @Test func aSearchToItsEndDropsWhatItDidntKeepFirst() throws {
    try area.write(searched(["1/9", "2/9"], [1, 1]), cap: 3)
    try area.write(searched(["7/9", "8/9", "1/9"], [2, 2, 1]), cap: 3)
    #expect(texts == (try sorted(["7/9", "8/9", "1/9"])))
    // Under the cap, what was there stays beside what's new.
    try area.write(searched(["9/9"], [1]), cap: 5)
    #expect(texts == (try sorted(["7/9", "8/9", "1/9", "9/9"])))
  }

  @Test func aSearchThatFoundOneKeepsEverythingThereAndItsOwnWhileTheyFit() throws {
    try area.write(searched(["1/9", "2/9"], [1, 1]), cap: 3)
    try area.write(searched(["7/9", "8/9"], [1, 3], found: true), cap: 3)
    #expect(texts == (try sorted(["1/9", "2/9", "8/9"])))
  }

  @Test func aFileThatIsntAnInputIsLeftOut() throws {
    try area.write(searched(["1/9"], [1]), cap: 10)
    try written("not=an input\n", to: area.folder.appendingPathComponent("0000000000000000.txt"))
    try written("choices=x\n", to: area.folder.appendingPathComponent("1111111111111111.txt"))
    #expect(texts == ["1/9"])
  }

  @Test func aFolderThatCantBeMadeIsAnError() throws {
    let home = area.folder.deletingLastPathComponent().deletingLastPathComponent()
    try written("a file", to: home)
    #expect(throws: FileError.self) { try area.write(searched(["1/9"], [1]), cap: 10) }
  }
}
