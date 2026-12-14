import Foundation
import Testing

@testable import Proptastic

@Suite struct ChildrenTests {
  @Test func aChildTakesTheParentsArgumentsButThoseThatPickTestsOrWriteWhereItWrites() {
    let given = [
      "--test-bundle-path", "/b/Tests", "--filter", "argv", "/b/Tests", "--testing-library",
      "swift-testing", "--event-stream-output-path", "/tmp/stream", "--event-stream-version", "0",
      "--skip=slow", "--xunit-output", "/x.xml", "--parallel",
    ]
    #expect(
      childArguments(given, id: "M.S/t()/S.swift:3:4") == [
        "--test-bundle-path", "/b/Tests", "/b/Tests", "--testing-library", "swift-testing",
        "--parallel", "--filter", #"^M\.S/t\(\)/S\.swift:3:4$"#,
      ])
  }

  @Test func everyOptionThatPicksTestsOrWritesWhereTheParentWritesIsLeftOut() {
    for option in parentsOwn {
      #expect(childArguments([option, "value", "kept"], id: "t") == ["kept", "--filter", "^t$"])
      #expect(childArguments([option + "=value", "kept"], id: "t") == ["kept", "--filter", "^t$"])
    }
  }

  @Test func aRegexsOwnCharactersAreEscaped() {
    #expect(escapedForRegex(#"\^$.|?*+()[]{}a-b"#) == #"\\\^\$\.\|\?\*\+\(\)\[\]\{\}a-b"#)
  }

  @Test func aTrapIsWhereTheRuntimesLastFatalLineSaysItIs() {
    let said = """
      ◇ Test crashing() started.
      A.swift:3: Fatal error: Unexpectedly found nil while unwrapping an Optional value
      Swift/ContiguousArrayBuffer.swift:691: Fatal error: Index out of range
      Current stack trace:
      0 libswiftCore.so
      """
    #expect(
      trapped(said: Data(said.utf8), signal: SIGILL)
        == Fault(
          message: "Swift/ContiguousArrayBuffer.swift:691: Fatal error: Index out of range",
          kind: .trapped(at: "Swift/ContiguousArrayBuffer.swift:691")))
  }

  @Test(arguments: [
    ("B.swift:7: Precondition failed: amount: 3", "B.swift:7"),
    ("C.swift:9: Assertion failed", "C.swift:9"),
    ("D.swift:1: Fatal error", "D.swift:1"),
  ])
  func aPreconditionAnAssertionAndAFatalErrorAreEachAPlace(line: String, place: String) {
    #expect(
      trapped(said: Data(("x\n" + line + "\n").utf8), signal: SIGTRAP).kind == .trapped(at: place))
    #expect(trapped(said: Data(line.utf8), signal: SIGTRAP).message == line)
  }

  @Test func aTrapTheRuntimeDidntNameIsItsSignal() {
    #expect(
      trapped(said: Data("Fatal error without a place\n".utf8), signal: SIGSEGV)
        == Fault(message: "crashed with SIGSEGV", kind: .trapped(at: "SIGSEGV")))
    for (signal, name) in [
      (SIGILL, "SIGILL"), (SIGTRAP, "SIGTRAP"), (SIGABRT, "SIGABRT"), (SIGBUS, "SIGBUS"),
    ] {
      #expect(trapped(said: Data(), signal: signal).kind == .trapped(at: name))
    }
    #expect(trapped(said: Data(), signal: 99).message == "crashed with signal 99")
    let notText = Data([0xFF]) + Data("\nA.swift:1: Fatal error\n".utf8)
    #expect(trapped(said: notText, signal: SIGILL).kind == .trapped(at: "SIGILL"))
  }

  #if os(macOS) || os(Linux)
    @Test func aChildNeverStartsChildrenOfItsOwn() throws {
      let run = try keptRun(Reporting { _ in }, in: Package())
      let kept = try #require(run.kept)
      let test = try #require(run.tested.test)
      #expect(Children.replaying(test, kept, [:]) != nil)
      #expect(Children.replaying(test, kept, [Children.variable: "/try.txt"]) == nil)
    }

    @Test func aChildThatCantStartDidntTrap() {
      let child = Child(
        executable: URL(fileURLWithPath: "/proptastic-tests/no-such-binary"), arguments: [],
        environment: [:])
      #expect(child.trapped() == nil)
    }
  #endif

  @Test func childrenCountEachOneStarted() {
    let tries = Seen()
    let children = Children(at: "A.swift:1") { running in
      tries.add(running.text)
      return nil
    }
    #expect(children.started == 0)
    #expect(children.trapped(.example(1)) == nil)
    #expect(children.trapped(.example(2)) == nil)
    #expect(children.started == 2)
    #expect(tries.all == ["at=A.swift:1\nexample=1\n", "at=A.swift:1\nexample=2\n"])
  }
}
