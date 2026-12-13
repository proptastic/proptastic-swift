import Foundation

/// How the test process was started: its environment, and its arguments, which say the host that
/// runs it.
struct Launch: ExpressibleByDictionaryLiteral {
  var environment: [String: String]
  var arguments: [String] = []

  init(environment: [String: String], arguments: [String] = []) {
    self.environment = environment
    self.arguments = arguments
  }

  /// An environment alone, with no arguments: proptastic's own tests' launch.
  init(dictionaryLiteral elements: (String, String)...) {
    self.init(environment: Dictionary(uniqueKeysWithValues: elements))
  }
}

extension Launch {
  /// This process's own launch.
  static var current: Launch {
    Launch(environment: ProcessInfo.processInfo.environment, arguments: CommandLine.arguments)
  }
}
