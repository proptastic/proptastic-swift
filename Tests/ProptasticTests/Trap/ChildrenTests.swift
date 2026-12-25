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

  @Test func aTrapLoggedByXcodebuildsRunnerIsAtTheSamePlaceInEveryChild() {
    let said = """
      Swift/ContiguousArrayBuffer.swift:692: Fatal error: Index out of range
      2026-12-14 21:10:48.405598-0600 xctest[66289:467884464] Swift/ContiguousArrayBuffer.swift:692: \
      Fatal error: Index out of range
      """
    #expect(
      trapped(said: Data(said.utf8), signal: SIGTRAP)
        == Fault(
          message: "Swift/ContiguousArrayBuffer.swift:692: Fatal error: Index out of range",
          kind: .trapped(at: "Swift/ContiguousArrayBuffer.swift:692")))
    #expect(unlogged("2026-12-14 21:10:48.4-0600 my app[1:2] A.swift:1") == "A.swift:1")
    let unsure = "2026-12-14 21:10:48-0600 x[1:2] A.swift:1"
    #expect(unlogged(unsure) == unsure)
    #expect(unlogged(" " + unsure) == " " + unsure)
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
      #expect(child.limit == 120)
    }

    /// A bundle's path alone doesn't make the host xcodebuild: SwiftPM's child keeps it and every
    /// `XCTest…` variable, as SwiftPM's runner was given them.
    @Test func aChildUnderSwiftPMIsTheTestBinaryStartedAgainForTheOneTest() throws {
      let launch = Launch(
        environment: ["KEPT": "1", Children.test: "^old$", "XCTestBundlePath": "/b/R.xctest"],
        arguments: ["/b/Tests", "--testing-library", "swift-testing", "--filter", "all"])
      let child = try #require(
        Child(replaying: "M.S/t()", from: URL(fileURLWithPath: "/d/t.child"), launched: launch))
      #expect(child.executable.path == "/b/Tests")
      #expect(
        child.arguments == ["--testing-library", "swift-testing", "--filter", #"^M\.S/t\(\)$"#])
      #expect(
        child.environment == [
          "KEPT": "1", Children.test: "^old$", "XCTestBundlePath": "/b/R.xctest",
          Children.variable: "/d/t.child", "SWIFT_BACKTRACE": "enable=no",
        ])
    }

    @Test func aLaunchThatNamesNoProgramHasNoChild() {
      let launch = Launch(environment: ["XCTestConfigurationFilePath": ""], arguments: [])
      #expect(
        Child(replaying: "t", from: URL(fileURLWithPath: "/t.child"), launched: launch) == nil)
    }

    @Test func aChildUnderXcodebuildIsItsRunnerWithTheBundleOutsideXcodebuildsSession() throws {
      let launch = Launch(
        environment: [
          "XCTestConfigurationFilePath": "", "XCTestSessionIdentifier": "S",
          "XCTestBundlePath": "/d/R.xctest", "XCTestBundleInjectPath": "/i.dylib",
          "DYLD_FRAMEWORK_PATH": "/d",
        ],
        arguments: ["/X/Agents/xctest", "-ApplePersistenceIgnoreState", "YES"])
      let child = try #require(
        Child(replaying: "M.S/t()", from: URL(fileURLWithPath: "/d/t.child"), launched: launch))
      #expect(child.executable.path == "/X/Agents/xctest")
      #expect(child.arguments == ["/d/R.xctest"])
      #expect(
        child.environment == [
          "DYLD_FRAMEWORK_PATH": "/d", Children.variable: "/d/t.child",
          "SWIFT_BACKTRACE": "enable=no", Children.test: #"^M\.S/t\(\)$"#,
        ])
    }

    @Test func aChildUnderXcodebuildWithNoBundleIsStartedAsUnderSwiftPM() throws {
      let launch = Launch(
        environment: ["XCTestConfigurationFilePath": ""], arguments: ["/X/xctest", "/b/R.xctest"])
      let child = try #require(
        Child(replaying: "t", from: URL(fileURLWithPath: "/t.child"), launched: launch))
      #expect(child.arguments == ["/b/R.xctest", "--filter", "^t$"])
      #expect(child.environment[Children.test] == nil)
    }

    /// Whether the pipe `held` is open at comes to its end, nothing holding it to write to, within
    /// `seconds`.
    private func ends(_ held: Int32, within seconds: TimeInterval) -> Bool {
      let given = Date() + seconds
      var bytes = [UInt8](repeating: 0, count: 64)
      while Date() < given {
        let count = read(held, &bytes, bytes.count)
        if count == 0 { return true }
        // less is that something holds it and has written nothing more
        if count < 0 { Thread.sleep(forTimeInterval: 0.05) }
      }
      return false
    }

    /// The child starts a process of its own that would outlive it, as a test runner may: both are
    /// stopped at the 1 second limit, and the limit holds where Foundation hears of a child's end
    /// only once every process it started has ended. Each holds a pipe open that nothing else
    /// does, so it ends once both have, though a container may never clear away what's left of
    /// them. They'd run for 5 minutes, so a busy machine can't take them for stopped.
    @Test func aChildThatRunsPastItsLimitIsStoppedWithWhatItStartedSayingSo() throws {
      let path = FileManager.default.temporaryDirectory
        .appendingPathComponent("proptastic-tests-\(UUID().uuidString)").path
      try #require(mkfifo(path, 0o600) == 0)
      defer { unlink(path) }
      let held = open(path, O_RDONLY | O_NONBLOCK)
      try #require(held >= 0)
      defer { close(held) }
      let script = "exec 3> '\(path)'; echo started >&3; sleep 300 & wait"
      var child = Child(
        executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", script], environment: [:])
      child.limit = 1
      let started = Date()
      let fault = child.trapped()
      #expect(Date().timeIntervalSince(started) < 60)
      #expect(ends(held, within: 60), "something the child started still runs")
      #expect(fault?.kind == Children.overTime)
      #expect(
        fault?.message
          == "proptastic: a child process replaying the crash ran 1 seconds without ending, so it "
          + "was stopped and the crash isn't shrunk: /bin/sh -c \(script)")
    }

    @Test func aChildThatSaysMoreThanAPipeHoldsBeforeItTrapsIsHeardToTheEnd() {
      let child = Child(
        executable: URL(fileURLWithPath: "/bin/sh"),
        arguments: [
          "-c",
          "yes said | head -n 50000 >&2; echo 'A.swift:2: Fatal error' >&2; kill -ILL $$",
        ],
        environment: [:])
      #expect(
        child.trapped() == Fault(message: "A.swift:2: Fatal error", kind: .trapped(at: "A.swift:2"))
      )
    }

    @Test func noChildStartsAfterOneWasStopped() {
      let children = Children(at: "A.swift:1") { _ in
        Fault(message: "stopped", kind: Children.overTime)
      }
      #expect(children.trapped(.example(1))?.kind == Children.overTime)
      #expect(children.trapped(.example(2)) == nil)
      #expect(children.started == 1)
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
