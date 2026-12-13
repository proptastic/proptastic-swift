import Foundation
import Testing

@testable import Proptastic

@Suite struct StoreTests {
  /// The temporary files left in `folder`.
  func leftovers(_ folder: URL) -> [String] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return names.filter { $0.hasSuffix(".tmp") }
  }

  @Test func aFileIsReplacedWholeAndLeavesNothingBehind() throws {
    let folder = scratch()
    let file = folder.appendingPathComponent("below/a.json")
    try Store.replace(file, with: "one")
    try Store.replace(file, with: "two")
    #expect(try Store.read(file) == "two")
    #expect(leftovers(folder.appendingPathComponent("below")).isEmpty)
  }

  @Test func aMissingFileIsNilAndAFolderAnError() throws {
    let folder = scratch()
    #expect(try Store.read(folder.appendingPathComponent("none")) == nil)
    #expect(throws: FileError(folder, "can't be read as text")) { try Store.read(folder) }
  }

  @Test func aFileThatCantBeWrittenIsAnError() throws {
    let folder = scratch()
    // Its own name fits, but not with the temporary file's around it.
    let file = folder.appendingPathComponent(String(repeating: "a", count: 250))
    #expect(throws: FileError(file, "can't be written")) { try Store.replace(file, with: "text") }
    #expect(!FileManager.default.fileExists(atPath: file.path))
  }

  @Test func aFileThatCantBeMovedIntoPlaceIsAnErrorAndLeavesNothing() throws {
    let folder = scratch()
    let file = folder.appendingPathComponent("taken")
    try written("x", to: file.appendingPathComponent("inside"))
    #expect(throws: FileError(file, "can't be moved into place")) {
      try Store.replace(file, with: "text")
    }
    #expect(leftovers(folder).isEmpty)
  }

  @Test func aFolderThatCantBeMadeIsAnError() throws {
    let folder = scratch()
    try written("a file", to: folder.appendingPathComponent("taken"))
    let file = folder.appendingPathComponent("taken/below/a.json")
    #expect(throws: FileError(file.deletingLastPathComponent(), "can't be made")) {
      try Store.replace(file, with: "text")
    }
  }

  @Test func deletingAFileThatIsntThereIsNoErrorButAFolderIs() throws {
    let folder = scratch()
    let file = folder.appendingPathComponent("a.txt")
    try Store.delete(file)
    try written("x", to: file)
    try Store.delete(file)
    #expect(!FileManager.default.fileExists(atPath: file.path))
    try written("x", to: folder.appendingPathComponent("full/x"))
    let full = folder.appendingPathComponent("full")
    #expect(throws: FileError(full, "can't be deleted")) { try Store.delete(full) }
  }

  @Test func theTextsInAFolderAreItsTxtFilesInOrderOfName() throws {
    let folder = scratch()
    for name in ["b.txt", "a.txt", "c.json", ".x.txt.1.0.tmp"] {
      try written(name, to: folder.appendingPathComponent(name))
    }
    #expect(Store.texts(in: folder).map(\.lastPathComponent) == ["a.txt", "b.txt"])
    #expect(Store.texts(in: folder.appendingPathComponent("none")).isEmpty)
  }

  @Test func anErrorNamesItsFile() {
    let error = FileError(URL(fileURLWithPath: "/a/b.json"), "isn't JSON")
    #expect(error.description == "/a/b.json: isn't JSON")
  }

  @Test func makingTheFolderWritesTheGitignore() throws {
    let package = scratch()
    let corpus = package.appendingPathComponent(".proptastic/corpus/a-1234abcd")
    try Folder.make(corpus)
    #expect(Folder.isFolder(corpus))
    #expect(!Folder.isFolder(package.appendingPathComponent(".proptastic/.gitignore")))
    #expect(!Folder.isFolder(package.appendingPathComponent("none")))
    #expect(contents(package.appendingPathComponent(".proptastic/.gitignore")) == Folder.gitignore)
  }

  @Test func aFolderThereAlreadyGetsNoneAndOneThereIsNeverTouched() throws {
    let home = scratch().appendingPathComponent(Folder.name)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    try Folder.make(home.appendingPathComponent("corpus/x"))
    #expect(!FileManager.default.fileExists(atPath: home.appendingPathComponent(".gitignore").path))
    try written("corpus/\n", to: home.appendingPathComponent(".gitignore"))
    Folder.ignoreCaches(in: home)
    #expect(contents(home.appendingPathComponent(".gitignore")) == "corpus/\n")
  }

  @Test func aFolderElsewhereGetsNone() throws {
    let package = scratch()
    try Folder.make(package.appendingPathComponent("my-corpus/x"))
    #expect(Folder.home(of: package.appendingPathComponent("my-corpus/x")) == nil)
    #expect(
      !FileManager.default.fileExists(atPath: package.appendingPathComponent(".gitignore").path))
    let inside = package.appendingPathComponent(".proptastic/corpus/x")
    #expect(Folder.home(of: inside)?.lastPathComponent == ".proptastic")
  }

  @Test func theGitignoreIsTheContractsText() {
    #expect(
      Folder.gitignore.split(separator: "\n", omittingEmptySubsequences: false).suffix(3) == [
        "fuzz/", "corpus/", "",
      ])
  }
}
