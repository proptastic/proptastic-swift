import Foundation
import Testing

@testable import Proptastic

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

@Suite struct ArmingTests {
  typealias Arming = Search.Arming

  @Test func nothingArmsASearchUnlessFuzzNamesAProperty() throws {
    #expect(try Arming.read([:]) == nil)
    #expect(try Arming.read(["PROPTASTIC_FUZZ": "  ", "PROPTASTIC_FUZZ_SEED": "0x1"]) == nil)
    let armed = try Arming.read(["PROPTASTIC_FUZZ": " Tests.Reader/parses() "])
    #expect(armed == Arming(property: "Tests.Reader/parses()"))
  }

  @Test func aSearchsSeedAndModulesAreReadAsSaid() throws {
    let armed = try Arming.read([
      "PROPTASTIC_FUZZ": "Tests.Reader/parses()", "PROPTASTIC_FUZZ_SEED": "0x5eed",
      "PROPTASTIC_FUZZ_COVER": " Reader, Codec ,, ",
    ])
    #expect(armed?.seed == Seed(0x5eed))
    #expect(armed?.modules == ["Reader", "Codec"])
    #expect(armed?.covered(testing: "ReaderTests") == ["Reader", "Codec"])
  }

  @Test func howLongAnInputMayRunIsReadInMilliseconds() throws {
    let armed = { (said: String) in
      try Arming.read(["PROPTASTIC_FUZZ": "a", "PROPTASTIC_FUZZ_INPUT_LIMIT": said])
    }
    #expect(try armed("250")?.limit == .milliseconds(250))
    #expect(try armed(" ")?.limit == .seconds(1))
  }

  @Test func aSeedThatIsntOneIsRefusedAsASeedIs() {
    let refusal = Seed.refusal(of: "12345", where: "PROPTASTIC_FUZZ_SEED")
    #expect(throws: SettingError(refusal)) {
      try Arming.read(["PROPTASTIC_FUZZ": "a", "PROPTASTIC_FUZZ_SEED": "12345"])
    }
  }

  @Test(
    arguments: [
      ("ReaderTests", ["ReaderTests", "Reader"]), ("Reader", ["Reader"]), ("Tests", ["Tests"]),
    ] as [(String, Set<String>)])
  func byDefaultTheTestsModuleAndTheModuleItTestsAreCovered(module: String, covered: Set<String>) {
    #expect(Arming(property: "a").covered(testing: module) == covered)
  }
}

/// A pipe's two ends, closed when it goes.
final class Ends {
  let reading: Int32
  let writing: Int32
  private var open = true

  init() {
    var ends: [Int32] = [0, 0]
    _ = pipe(&ends)
    (reading, writing) = (ends[0], ends[1])
  }

  /// Writes `text` into it.
  func send(_ text: String) {
    _ = Array(text.utf8).withUnsafeBytes { write(writing, $0.baseAddress, $0.count) }
  }

  /// What's been written into it and not yet read, up to 4 KiB.
  func received() -> String {
    var bytes = [UInt8](repeating: 0, count: 4096)
    guard Search.Stdio.waiting(reading) else { return "" }
    let count = bytes.withUnsafeMutableBytes { read(reading, $0.baseAddress, $0.count) }
    return String(bytes: bytes.prefix(max(count, 0)), encoding: .utf8) ?? ""
  }

  /// Closes the end it's written at, so a reader reads its end.
  func end() {
    if open { close(writing) }
    open = false
  }

  deinit {
    close(reading)
    end()
  }
}

@Suite struct StdioTests {
  @Test func eachAnswerIsALineOfTabbedFieldsTheFirstOnALineOfItsOwn() {
    let (output, input) = (Ends(), Ends())
    let stdio = Search.Stdio(output: output.writing, input: input.reading)
    stdio.say(["STARTED", "Tests.Reader/parses()", "60"])
    stdio.say(["SEARCHED", "1", "2"])
    #expect(input.received().isEmpty)
    #expect(output.received() == "\nSTARTED\tTests.Reader/parses()\t60\nSEARCHED\t1\t2\n")
  }

  @Test func aStopLineStopsItWithoutWaitingForOne() {
    let (output, input) = (Ends(), Ends())
    let stdio = Search.Stdio(output: output.writing, input: input.reading)
    #expect(!stdio.stopping)
    input.send("PROGRESS\n\tST")
    #expect(!stdio.stopping)
    input.send("OP \r\nmore")
    #expect(stdio.stopping)
    input.send("\nPROGRESS\n")
    #expect(stdio.stopping)
    #expect(output.received().isEmpty)
  }

  @Test func anInputThatEndsNeverStopsIt() {
    let (output, input) = (Ends(), Ends())
    let stdio = Search.Stdio(output: output.writing, input: input.reading)
    input.send("not STOP\nSTOPPED\n")
    input.end()
    #expect(!stdio.stopping)
    #expect(!stdio.stopping)
    #expect(output.received().isEmpty)
  }

  @Test func theProcesssOwnAreItsCoverageStdioAndOneSearch() {
    let process = Search.Wiring.process
    #expect(process.probes(["Elsewhere"]) is SanitizerCoverage)
    #expect(process.answers() is Search.Stdio)
    #expect(process.first())
    #expect(!process.first())
  }
}
