import Foundation
import Testing

@testable import Proptastic

@Suite struct CounterexamplesTests {
  func parsed(_ text: String) throws -> Counterexample {
    try Counterexample(parsing: text)
  }

  /// What a file that isn't a counterexample is said to be.
  func refusal(_ text: String) -> String? {
    do {
      _ = try parsed(text)
      return nil
    } catch {
      return (error as? FileError.Problem)?.description
    }
  }

  @Test func aCounterexampleIsReadWithItsIDSeedAndChoices() throws {
    let saved = try parsed("id=cd0f159a6\r\nseed=-1\r\nchoices=199/4294967295\r\n")
    #expect(saved.id == "cd0f159a6")
    #expect(saved.seed == .max)
    #expect(saved.choices.text == "199/4294967295")
    #expect(saved.tzdb == nil)
    #expect(saved.id(of: "renamed#since()") == "cd0f159a6")
  }

  @Test func aCounterexampleInARegionZoneIsReadAndWrittenWithItsTzdb() throws {
    let saved = try parsed("id=cd0f159a6\nseed=1\nchoices=0/1\ntzdb=2026f\n")
    #expect(saved.tzdb == "2026f")
    #expect(saved.text(id: "cd0f159a6") == "id=cd0f159a6\nseed=1\nchoices=0/1\ntzdb=2026f\n")
  }

  @Test func aLineItDoesntKnowIsSkippedAndALoneLineEndIsRead() throws {
    let saved = try parsed(
      "later=1\nno equals\nid=cd0f159a6\nseed=-9223372036854775808\nchoices=0/1")
    #expect(saved.seed == 1 << 63)
    #expect(saved.choices.text == "0/1")
  }

  @Test func aFileFromBeforeIDsGetsTheIDTheLibraryWouldHaveWritten() throws {
    let saved = try parsed("seed=18446744073709551615\nchoices=199/4294967295\n")
    #expect(saved.id == nil)
    #expect(saved.seed == .max)
    #expect(saved.id(of: "com.example.SortProperties#smallNumbersOnly()") == "cd0f159a6")
  }

  @Test func whatIsntACounterexampleIsSaid() {
    #expect(refusal("seed=1\n") == "isn't a counterexample: it needs a seed= and a choices= line")
    #expect(refusal("choices=\n") == "isn't a counterexample: it needs a seed= and a choices= line")
    #expect(
      refusal("id=c12\nseed=1\nchoices=\n")
        == "`id=c12` isn't a counterexample's id, a c and eight lower-case hex digits")
    #expect(
      refusal("format=2\nid=c4f1a2b9e\nseed=1\nchoices=0/1\n")
        == "`format=2` is a later form of a counterexample's file than this proptastic reads")
    #expect(refusal("seed=+1\nchoices=\n") == "`seed=+1` isn't a seed, a 64-bit number")
    #expect(refusal("seed=-\nchoices=\n") == "`seed=-` isn't a seed, a 64-bit number")
    #expect(refusal("seed=\nchoices=\n") == "`seed=` isn't a seed, a 64-bit number")
    #expect(refusal("seed=0x1\nchoices=\n") == "`seed=0x1` isn't a seed, a 64-bit number")
    #expect(
      refusal("seed=18446744073709551616\nchoices=\n")
        == "`seed=18446744073709551616` isn't a seed, a 64-bit number")
    #expect(refusal("seed=1\nchoices= 0/1\n")?.contains("a space too many") == true)
    #expect(refusal("seed=1\nchoices=x\n")?.contains("isn't a choice") == true)
  }

  @Test func aSavedCounterexampleIsWrittenAsItIsRead() throws {
    let store = Counterexamples(dir: scratch(), property: "a.B#c()")
    let drawn = Counterexample(seed: .max, choices: try choices("199/4294967295 1"))
    let id = try store.save(drawn)
    #expect(id == Names.counterexampleID(of: "a.B#c()", "199/4294967295 1/18446744073709551615"))
    #expect(
      contents(store.file)
        == "id=\(id)\nseed=-1\nchoices=199/4294967295 1/18446744073709551615\n")
    #expect(store.file.lastPathComponent == Names.name("a.B#c()") + ".txt")
    #expect(store.file.deletingLastPathComponent().lastPathComponent == "counterexamples")
    #expect(try store.saved()?.seed == .max)
    #expect(Counterexample(seed: 5, choices: try choices("")).text(id: id).contains("\nseed=5\n"))
  }

  @Test func savingTheSameChoicesAgainKeepsTheID() throws {
    let store = Counterexamples(dir: scratch(), property: "a.B#c()")
    try written("id=c12345678\nseed=1\nchoices=3/9 4/9\n", to: store.file)
    #expect(store.id(of: try choices("3/10 4/10")) == "c12345678")
    #expect(
      try store.save(Counterexample(seed: 2, choices: try choices("3/10 4/10"))) == "c12345678")
    #expect(try store.saved()?.seed == 2)
    let other = try store.save(Counterexample(seed: 2, choices: try choices("3/10 5/10")))
    #expect(other == Names.counterexampleID(of: "a.B#c()", "3/10 5/10"))
    #expect(store.id(of: try choices("3/10")) == Names.counterexampleID(of: "a.B#c()", "3/10"))
  }

  @Test func aFileFromBeforeIDsKeepsTheIDItsChoicesHashTo() throws {
    let store = Counterexamples(dir: scratch(), property: "a.B#c()")
    try written("seed=1\nchoices=3\n", to: store.file)
    // the id hashes the text as that file wrote it, not as a writer writes it now
    let kept = try store.save(Counterexample(seed: 1, choices: try choices("3/1")))
    #expect(kept == Names.counterexampleID(of: "a.B#c()", "3"))
  }

  @Test func aRefusedFileIsAnErrorNamingItAndGetsANewID() throws {
    let store = Counterexamples(dir: scratch(), property: "a.B#c()")
    #expect(try store.saved() == nil)
    try written("format=2\nseed=1\nchoices=3/9\n", to: store.file)
    #expect(throws: FileError.self) { try store.saved() }
    #expect(store.id(of: try choices("3/9")) == Names.counterexampleID(of: "a.B#c()", "3/9"))
  }

  @Test func deletingTheSavedCounterexampleLeavesNone() throws {
    let store = Counterexamples(dir: scratch(), property: "a.B#c()")
    try store.save(Counterexample(seed: 1, choices: try choices("0/1")))
    try store.delete()
    #expect(try store.saved() == nil)
    try store.delete()
  }

  @Test func aCounterexampleThatCantBeSavedOrDeletedSaysSo() throws {
    let dir = scratch()
    try written("a file", to: dir.appendingPathComponent("taken"))
    let store = Counterexamples(dir: dir.appendingPathComponent("taken"), property: "a.B#c()")
    #expect(throws: FileError(store.file.deletingLastPathComponent(), "can't be made")) {
      try store.save(Counterexample(seed: 1, choices: try choices("0/1")))
    }
    let held = Counterexamples(dir: dir, property: "a.B#c()")
    try written("x", to: held.file.appendingPathComponent("inside"))
    #expect(throws: FileError(held.file, "can't be deleted")) { try held.delete() }
  }
}
