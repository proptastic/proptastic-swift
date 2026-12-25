// The test binary, started again as SwiftPM started this process, to run one test: on a Mac
// `swiftpm-testing-helper` loading the bundle, on Linux the `….xctest` itself, each given
// `--testing-library swift-testing`, so a rerun line names `swift test`, as a reader's does.
import Foundation

enum Child {
  /// The options of this process's command line a child doesn't take on: those that pick tests,
  /// and those that write where this run writes.
  static let parentsOwn: Set<String> = [
    "--filter", "--skip", "--event-stream-output-path", "--event-stream-version",
    "--experimental-event-stream-version", "--xunit-output", "--attachments-path",
    "--experimental-attachments-path", "--configuration-path", "--repetitions", "--repeat-until",
  ]

  /// The variables that would change what a property prints, beyond its settings: the width and
  /// the colour, as a terminal or SwiftPM sets them.
  static let unset: Set<String> = ["COLUMNS", "NO_COLOR", "FORCE_COLOR", "CLICOLOR_FORCE", "TERM"]

  /// What `property`'s test printed, its standard output and error as one, run alone under
  /// `under` and its seed, with the properties that fail on purpose on. One that crashes runs
  /// twice, replaying on, its files in a folder of its own, and what the second printed is said.
  static func run(_ property: Failing, under: [String: String]) throws -> String {
    guard property.crashes else { return try once(property, under: under) }
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("proptastic-docs-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    var replaying = under
    replaying["PROPTASTIC_REPLAY"] = "true"
    replaying["PROPTASTIC_DIR"] = folder.path
    _ = try once(property, under: replaying)
    return try once(property, under: replaying)
  }

  /// What `property`'s test printed, run once alone under `under`.
  private static func once(_ property: Failing, under: [String: String]) throws -> String {
    let arguments = Self.holding(property.test, CommandLine.arguments)
    let process = Process()
    switch property.framework {
    case .swiftTesting:
      process.executableURL = URL(fileURLWithPath: arguments[0])
      process.arguments = Self.arguments(
        Array(arguments.dropFirst()), test: property.test)
    case .xctest:
      (process.executableURL, process.arguments) = xctest(property.test, given: arguments)
    }
    process.environment = environment(property, under: under)
    let printed = Pipe()
    process.standardOutput = printed
    process.standardError = printed
    try process.run()
    let said = printed.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    // A run that printed what isn't UTF-8 prints nothing a page can show, so its holding fails.
    return String(bytes: said, encoding: .utf8) ?? ""
  }

  /// `arguments`, this process's, with the test binary its target's own that holds `test`. Up to
  /// Swift 6.3 one binary holds every target's tests; from 6.4 each target has its own beside the
  /// others, `StepsTests.xctest` on a Mac and `StepsTests-test-runner` on Linux.
  static func holding(_ test: String, _ arguments: [String]) -> [String] {
    let target = String(test.prefix { $0 != "." })
    return arguments.map { argument in
      let binary = URL(fileURLWithPath: argument)
      let runner = binary.deletingLastPathComponent().appendingPathComponent(
        "\(target)-test-runner")
      let own = binary.lastPathComponent
      var bundled: URL?
      if argument.hasSuffix("/\(own).xctest/Contents/MacOS/\(own)") {
        bundled =
          binary.appendingPathComponent(
            "../../../../\(target).xctest/Contents/MacOS/\(target)"
          ).standardizedFileURL
      } else if own.hasSuffix("-test-runner") {
        bundled = runner
      }
      guard let bundled, FileManager.default.fileExists(atPath: bundled.path) else {
        return argument
      }
      return bundled.path
    }
  }

  /// This process's arguments, `given`, without the options `parentsOwn` names and their values,
  /// then a filter that picks `test` alone, as its rerun line does: its id up to its name's `(`,
  /// anchored at both ends, so a page's suite can hold several properties that fail.
  static func arguments(_ given: [String], test: String) -> [String] {
    var kept: [String] = []
    var skipping = false
    for argument in given {
      let option = String(argument.prefix { $0 != "=" })
      if skipping {
        skipping = false
      } else if parentsOwn.contains(option) {
        skipping = option == argument
      } else {
        kept.append(argument)
      }
    }
    let name = String(test.prefix { $0 != "(" })
    return kept + ["--filter", "^" + escapedForRegex(name) + "\\("]
  }

  /// The command that runs the XCTest method `test` alone, as `swift test` runs XCTest: on a Mac,
  /// Apple's `xctest` tool, through `xcrun`, given the bundle `swiftpm-testing-helper` was given
  /// (`--test-bundle-path`, the executable inside it); on Linux, the `….xctest` itself, this
  /// process's executable, given the test alone.
  static func xctest(_ test: String, given arguments: [String]) -> (URL, [String]) {
    #if os(macOS)
      let path = arguments.firstIndex(of: "--test-bundle-path").map { arguments[$0 + 1] } ?? ""
      let bundle = path.range(of: ".xctest/").map { String(path[..<$0.lowerBound]) + ".xctest" }
      return (URL(fileURLWithPath: "/usr/bin/xcrun"), ["xctest", "-XCTest", test, bundle ?? path])
    #else
      return (URL(fileURLWithPath: arguments[0]), [test])
    #endif
  }

  /// This process's environment, without proptastic's settings and what `unset` names, and with
  /// the properties that fail on purpose on, the seed, and `under`: each run starts from no saved
  /// counterexample and no corpus, so the seed alone says what it draws.
  static func environment(_ property: Failing, under: [String: String]) -> [String: String] {
    var environment = ProcessInfo.processInfo.environment.filter { name, _ in
      !name.hasPrefix("PROPTASTIC_") && !unset.contains(name)
    }
    environment["PROPTASTIC_DOCS_FAILING"] = "1"
    environment["PROPTASTIC_SEED"] = property.seed
    environment["PROPTASTIC_CORPUS"] = "off"
    environment["PROPTASTIC_REPLAY"] = "false"
    return environment.merging(under) { _, given in given }
  }

  /// `text` with each character a regular expression reads as more than itself escaped.
  static func escapedForRegex(_ text: String) -> String {
    let special = Set("\\^$.|?*+()[]{}")
    return text.reduce(into: "") { escaped, character in
      if special.contains(character) { escaped.append("\\") }
      escaped.append(character)
    }
  }
}
