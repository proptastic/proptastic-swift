import Foundation
import Testing

/// The `rerun:` line, and the `replay:` line made as it is (decision 226), (decisions 14, 16, 63 and
/// 142; the `rerun` binding, E3): the command that runs
/// the one test that failed again, from the seed it failed on, as it's typed.
///
/// Under SwiftPM, `swift test --filter '<Module>.<Suite>/<test>\('`: Swift Testing matches the
/// filter, a regex, against the test's whole id, so it's anchored at the name's `(`; an XCTest
/// method's, `swift test --filter '<Module>.<Class>/<method>$'`, anchored at its end. On a Mac an
/// XCTest class that XCTest names other than `<Module>.<Class>`, one declared inside another type
/// or named with `@objc(…)`, is one no `--filter` selects, as `swift test` hands XCTest the
/// filtered names and XCTest finds the class by its runtime name alone: its line runs the bundle
/// with Apple's tool, `xcrun xctest -XCTest '<runtime class>/<method>' <bundle>`. Under
/// `xcodebuild`, `xcodebuild test -scheme <scheme> -destination 'id=<device>'
/// -only-testing:'<Target>/<Suite>/<test>()'`, an XCTest class there by its runtime name too,
/// the scheme and the run destination's id as
/// xcodebuild tells the test them, with `-testPlan` where the plan isn't the scheme's own; `…`
/// for the reader to fill in where it doesn't tell them. Each setting is written
/// `TEST_RUNNER_PROPTASTIC_…`, as only those reach a test there (S12). Each comes after the
/// seed's variable. With `PROPTASTIC_COMMANDS=proptastic`, which the CLI sets on every run it
/// starts, it's the CLI's on any host, `proptastic run --only='<id>' --seed=0x…`. Where the host
/// can't be told, there's no line.
///
/// The line keeps the settings that shaped the run (decision 142): a seed draws the same tries
/// only under the same tries asked. On the host's line each is a variable after the seed's; the CLI
/// takes the tries and the profile as options after the seed, and the rest as variables before
/// the command.
enum Rerun {
  /// The hosts whose command a rerun line can be written in.
  enum Host {
    case cli, swiftPM, xcodebuild
  }

  /// The settings a seed reproduces a failure only under, in the order a rerun line writes them,
  /// each by its variable, with the option the CLI takes it as, if it takes one.
  static let shaping: [Shaping] = [
    Shaping(variable: "PROPTASTIC_TRIES", option: "tries"),
    Shaping(variable: "PROPTASTIC_PROFILE", option: "profile"),
    Shaping(variable: "PROPTASTIC_CERTAINTY"), Shaping(variable: "PROPTASTIC_INCOMPLETE"),
  ]

  /// The host `launch` says runs the test: the CLI when `commands`, `PROPTASTIC_COMMANDS`, says
  /// `proptastic`; SwiftPM, which hands Swift Testing `--testing-library`; `xcodebuild`, which
  /// hands XCTest its configuration's file; SwiftPM again for XCTest, run as the package's
  /// `….xctest` on Linux and by Apple's `xctest` tool on a Mac; else none.
  static func host(of launch: Launch, commands: String?) -> Host? {
    if commands == "proptastic" { return .cli }
    if launch.arguments.contains("--testing-library") { return .swiftPM }
    if launch.environment["XCTestConfigurationFilePath"] != nil { return .xcodebuild }
    let runner = launch.arguments.first?.split(separator: "/").last ?? ""
    return runner == "xctest" || runner.hasSuffix(".xctest") ? .swiftPM : nil
  }

  /// The line that runs `test` again from `seed`, a ``Seed`` or a seed as a refusal writes it, as
  /// `launch` and `commands` say the host; none where the host can't be told.
  static func line(
    _ test: Tested.Identity, seed: some CustomStringConvertible, launch: Launch, commands: String?
  ) -> String? {
    guard let host = host(of: launch, commands: commands) else { return nil }
    let seeding = Shaping(variable: "PROPTASTIC_SEED", option: "seed", value: seed.description)
    let shaped = shaping.compactMap { $0.said(in: launch.environment) }
    return command(test, with: [seeding] + shaped, on: host, launch)
  }

  /// The line that runs one input of `test` alone, from its replay token (decision 226): the rerun
  /// line's command, given `token` in the seed's place, or the variable alone where the host can't
  /// be told. No other setting shapes that run, so none is kept.
  static func replay(
    _ test: Tested.Identity, token: Token, launch: Launch, commands: String?
  ) -> String {
    let given = Shaping(
      variable: "PROPTASTIC_REPLAY", option: "replay", value: token.description)
    guard let host = host(of: launch, commands: commands) else {
      return "\(given.variable)=\(given.value)"
    }
    return command(test, with: [given], on: host, launch)
  }

  /// The command that runs `test` alone `with` settings, in order: on `host`, each a variable
  /// before it, or an option after it where the CLI takes it as one.
  private static func command(
    _ test: Tested.Identity, with settings: [Shaping], on host: Host, _ launch: Launch
  ) -> String {
    let variables = settings.map(\.written)
    switch host {
    case .cli:
      let options = settings.compactMap { one in one.option.map { " --\($0)=\(one.value)" } }
      let only = quoted(Kept.identity(of: test).id)
      return settings.filter { $0.option == nil }.map(\.written).joined()
        + "proptastic run --only=\(only)" + options.joined()
    case .swiftPM:
      if let selector = runtimeSelector(test), let bundle = bundle(of: launch) {
        return variables.joined() + "xcrun xctest -XCTest \(quoted(selector)) " + shell(bundle)
      }
      return variables.joined() + "swift test --filter \(quoted(filter(test)))"
    case .xcodebuild:
      let only = ([test.moduleName] + (runtimeSelector(test).map { [$0] } ?? test.nameComponents))
        .joined(separator: "/")
      return variables.map { "TEST_RUNNER_" + $0 }.joined()
        + "xcodebuild test \(scheme(launch.environment)) -only-testing:\(quoted(only))"
    }
  }

  /// An XCTest method by the class name XCTest selects it by on Apple's platforms, where that
  /// isn't `Module.Class`, `_TtCC6Module5Outer5Inner/testIt`; nil for any other test.
  static func runtimeSelector(_ test: Tested.Identity) -> String? {
    guard let runtimeClass = test.runtimeClass, let method = test.nameComponents.last else {
      return nil
    }
    return runtimeClass + "/" + method
  }

  /// The test bundle `launch` ran, the `….xctest` Apple's `xctest` tool was given; nil where it
  /// wasn't given one.
  static func bundle(of launch: Launch) -> String? {
    launch.arguments.last { $0.hasSuffix(".xctest") }
  }

  /// What `xcodebuild test` is told to build and where to run, as xcodebuild tells the test in
  /// `environment`: the scheme, the test plan where it isn't named for the scheme, and the run
  /// destination by its device's id; `…` where it doesn't say the scheme and the device. Run where
  /// xcodebuild ran, as SwiftPM's line is run in the package.
  static func scheme(_ environment: [String: String]) -> String {
    guard let scheme = environment["XCODE_SCHEME_NAME"], !scheme.isEmpty,
      let device = environment["RUN_DESTINATION_DEVICE_UDID"], !device.isEmpty
    else { return "…" }
    let plan = environment["XCODE_TEST_PLAN_NAME"].flatMap { plan in
      plan.isEmpty || plan == scheme ? nil : " -testPlan \(shell(plan))"
    }
    return "-scheme \(shell(scheme))\(plan ?? "") -destination \(shell("id=" + device))"
  }

  /// `test`'s id as a regex `--filter` matches it by alone, any character a regex reads as syntax
  /// escaped: for Swift Testing, `Module.Suite/sort\(`, its name up to the `(`, anchored at the
  /// `(`; for an XCTest method, `Module.Class/testSort$`, anchored at its end.
  static func filter(_ test: Tested.Identity) -> String {
    let names =
      test.nameComponents.dropLast()
      + test.nameComponents.suffix(1).map { name in
        String(name.prefix { $0 != "(" })
      }
    let id = test.moduleName + "." + names.joined(separator: "/")
    return id.map { character in
      "\\^$|?*+()[]{}".contains(character) ? "\\\(character)" : String(character)
    }.joined() + (test.isMethod ? "$" : "\\(")
  }

  /// `value` as the shell reads it: as typed when it's only ASCII letters, digits and `._+-`, else
  /// quoted.
  static func shell(_ value: String) -> String {
    let plain = value.unicodeScalars.allSatisfy { scalar in
      scalar.isASCII
        && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)
          || "._+-".unicodeScalars.contains(scalar))
    }
    return plain ? value : quoted(value)
  }

  /// `text` in single quotes, each quote in it closed, escaped and opened again.
  static func quoted(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
  }
}

/// A setting that shaped the run, as a rerun line keeps it: its variable, and the option the CLI
/// takes it as, if it takes one.
struct Shaping {
  var variable: String
  var option: String?
  /// Its value as the shell reads it, once the run's environment has said it.
  var value = ""

  /// This setting as `environment` sets it, trimmed and as the shell reads it, the profile in
  /// lower case; nil when it's unset or blank.
  func said(in environment: [String: String]) -> Shaping? {
    guard let given = environment[variable]?.trimmingWhitespace(), !given.isEmpty else {
      return nil
    }
    let value = variable == "PROPTASTIC_PROFILE" ? given.lowercased() : given
    return Shaping(variable: variable, option: option, value: Rerun.shell(value))
  }

  /// It as a variable before a command: `PROPTASTIC_TRIES=20000 `.
  var written: String { "\(variable)=\(value) " }
}
