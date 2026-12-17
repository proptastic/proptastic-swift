import Foundation
import Testing

@testable import Proptastic

@Suite struct RunningTests {
  @Test func eachTryIsWrittenALineAPieceAfterWhereItsPropertyIs() throws {
    let at = "SumTests/SumTests.swift:12"
    #expect(Running(at: at, trying: .example(2)).text == "at=\(at)\nexample=2\n")
    #expect(
      Running(at: at, trying: .random(seed: Seed(0x5eed), index: 3)).text
        == "at=\(at)\nseed=0x5eed\ntry=3\n")
    let choices = try choices("1/9 0/1")
    #expect(
      Running(at: at, trying: .choices(choices), crashed: true).text
        == "at=\(at)\nchoices=1/9 0/1\ncrashed\n")
    #expect(
      Running(at: at, trying: .searched(seed: Seed(0x5eed), number: 2_400, choices: choices)).text
        == "at=\(at)\nsearch=0x5eed\ntry=2400\nchoices=1/9 0/1\n")
  }

  @Test(arguments: [
    Trying.example(1), .random(seed: Seed(0x5eed), index: 0), .choices(Choices(under(9, [7, 0]))),
    .choices(Choices([])), .searched(seed: Seed(0x1), number: 1, choices: Choices(under(9, [7]))),
  ])
  func eachTryIsReadAsItsWritten(trying: Trying) {
    let written = Running(at: "A.swift:1", trying: trying)
    #expect(Running(parsing: written.text) == written)
    let crashed = Running(at: "A.swift:1", trying: trying, crashed: true)
    #expect(Running(parsing: written.text + Running.crashedLine) == crashed)
  }

  @Test(arguments: [
    "example=1\n", "at=A.swift:1\n", "at=A.swift:1\nseed=0x5eed\n", "at=A.swift:1\ntry=3\n",
    "at=A.swift:1\nseed=5eed\ntry=3\n", "at=A.swift:1\nseed=0x5eed\ntry=three\n",
    "at=A.swift:1\nexample=one\n", "at=A.swift:1\nchoices=1 /9\n",
    "at=A.swift:1\nsearch=0x1\nchoices=1/9\n", "at=A.swift:1\nsearch=1\ntry=2\nchoices=1/9\n",
    "at=A.swift:1\nsearch=0x1\ntry=2\n",
  ])
  func aFileThatDoesntSayWhereAndWhichTryIsNone(text: String) {
    #expect(Running(parsing: text) == nil)
  }

  @Test func aLineItDoesntKnowIsSkipped() {
    #expect(
      Running(parsing: "at=A.swift:1\nfrom=elsewhere\nexample=4\nwhatever\n")
        == Running(at: "A.swift:1", trying: .example(4)))
  }
}
