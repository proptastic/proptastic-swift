import Foundation
import Testing

@testable import Proptastic

@Suite struct CorpusTests {
  func corpus(_ root: URL = scratch(), shape: String = "Digits") -> Corpus {
    Corpus(root: root, key: "Module.Suite/sum()", shape: shape)
  }

  @Test func anEntryIsReadFromItsFile() throws {
    let text =
      "proptastic.corpus/v1\r\nchoices=1/1 124/255 0/1\r\ndomain= 3f1c \r\ninput=xs = [124]\\nys\r\n"
    let entry = try #require(Entry(name: "a.txt", text: text))
    #expect(entry.choices.text == "1/1 124/255 0/1")
    #expect(entry.domain == "3f1c")
    #expect(entry.input == "xs = [124]\nys")
    let bare = try #require(Entry(name: "b.txt", text: "choices=\n"))
    #expect(bare.domain.isEmpty && bare.input.isEmpty && bare.choices.choices.isEmpty)
    #expect(Entry(name: "c.txt", text: "domain=1\n") == nil)
    #expect(Entry(name: "d.txt", text: "choices=x\n") == nil)
  }

  @Test func anEntryIsWrittenAsItIsRead() throws {
    let entry = Entry(name: "a.txt", choices: try choices("7"), domain: "ab", input: "x\ny")
    #expect(
      entry.text == "proptastic.corpus/v1\nchoices=7/18446744073709551615\ndomain=ab\ninput=x\\ny\n"
    )
    #expect(Entry(name: "a.txt", text: entry.text)?.input == "x\ny")
  }

  @Test func theFolderIsNamedByTheKeyAndDescribesItsProperty() throws {
    let root = scratch()
    let corpus = corpus(root)
    #expect(corpus.folder == root.appendingPathComponent(Names.name("Module.Suite/sum()")))
    try corpus.describe()
    let file = corpus.folder.appendingPathComponent("property.txt")
    let said = "key=Module.Suite/sum()\ndomain=\(Names.fingerprint("Digits"))\nshape=Digits\n"
    #expect(contents(file) == said)
    let written = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate]
    try corpus.describe()
    #expect(
      try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        == written as? Date)
    try Corpus(root: root, key: "Module.Suite/sum()", shape: "Other").describe()
    #expect(contents(file)?.hasSuffix("shape=Other\n") == true)
  }

  @Test func anInputIsAddedOnceAndAStaleOneWrittenAgain() throws {
    let root = scratch()
    let old = corpus(root, shape: "Old")
    #expect(try old.add(try choices("3/9"), input: "3"))
    #expect(try !old.add(try choices("3/9"), input: "3"))
    let now = corpus(root)
    let entries = now.entries()
    #expect(entries.count == 1)
    #expect(entries.first?.isStale(under: now.fingerprint) == true)
    #expect(entries.first?.name == Names.entry(try choices("3/9")))
    #expect(try now.add(try choices("3/9"), input: "3"))
    #expect(now.entries().first?.isStale(under: now.fingerprint) == false)
  }

  @Test func aFileOfAnEntrysNameThatIsntOneIsLeftAsItIs() throws {
    let corpus = corpus()
    let file = corpus.folder.appendingPathComponent(Names.entry(try choices("1/1")))
    try written("not an entry", to: file)
    #expect(try !corpus.add(try choices("1/1"), input: "1"))
    #expect(contents(file) == "not an entry")
  }

  @Test func entriesAreReplayedFewerChoicesFirstThenSmallerThenByName() throws {
    let corpus = corpus()
    for text in ["5/9", "1/9 0/9", "2/9", "1/9 1/9"] {
      try corpus.add(try choices(text), input: text)
    }
    try written("half", to: corpus.folder.appendingPathComponent("0000.txt"))
    try corpus.describe()
    #expect(corpus.entries().map(\.choices.text) == ["2/9", "5/9", "1/9 0/9", "1/9 1/9"])
    let one = Entry(name: "b.txt", choices: try choices("1/1"), domain: "", input: "")
    var other = one
    other.name = "a.txt"
    #expect(Entry.replayedBefore(other, one))
    #expect(!Entry.replayedBefore(one, other))
    #expect(!Entry.replayedBefore(one, one))
  }

  @Test func aCorpusThatIsntThereHasNoEntries() {
    #expect(corpus().entries().isEmpty)
  }

  @Test func aCorpusWhoseFolderCantBeMadeSaysSo() throws {
    let root = scratch()
    try written("a file", to: root.appendingPathComponent("taken"))
    let corpus = corpus(root.appendingPathComponent("taken"))
    #expect(throws: FileError(corpus.folder, "can't be made")) { try corpus.describe() }
    #expect(throws: FileError(corpus.folder, "can't be made")) {
      try corpus.add(try choices("1/1"), input: "1")
    }
  }

  @Test func anEntryThatCantBeReadIsAnError() throws {
    let corpus = corpus()
    let file = corpus.folder.appendingPathComponent(Names.entry(try choices("1/1")))
    try written("x", to: file.appendingPathComponent("inside"))
    #expect(throws: FileError(file, "can't be read as text")) {
      try corpus.add(try choices("1/1"), input: "1")
    }
  }

  @Test func fewerChoicesComeFirstThenSmallerValuesWhateverTheirNames() throws {
    let entry = { (name: String, text: String) in
      Entry(name: name, choices: try choices(text), domain: "", input: "")
    }
    #expect(Entry.replayedBefore(try entry("b", "9/9"), try entry("a", "1/9 1/9")))
    #expect(!Entry.replayedBefore(try entry("a", "1/9 1/9"), try entry("b", "9/9")))
    #expect(Entry.replayedBefore(try entry("b", "2/9"), try entry("a", "5/9")))
    #expect(!Entry.replayedBefore(try entry("a", "5/9"), try entry("b", "2/9")))
    #expect(Entry.replayedBefore(try entry("a", "2/9"), try entry("b", "2/7")))
    #expect(!Entry.replayedBefore(try entry("b", "2/9"), try entry("a", "2/7")))
  }
}
