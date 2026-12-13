/// A setting proptastic reads, by its environment variable, the same name in every edition
/// (the contract's `settings`). Swift reads the environment only: no other way to set one (E1).
public enum Setting: String, CaseIterable, Sendable {
  case seed = "SEED"
  case tries = "TRIES"
  case shrink = "SHRINK"

  /// The variable that sets it: `PROPTASTIC_SEED`.
  public var variable: String { "PROPTASTIC_" + rawValue }
}

/// The settings a property starts with, read once from the environment.
public struct Settings: Equatable, Sendable {
  /// `PROPTASTIC_SEED`, when it's set.
  public var seed: Seed?
  /// `PROPTASTIC_TRIES`, when it's set.
  public var tries: Int?
  /// `PROPTASTIC_SHRINK`: on unless it says `false`.
  public var shrink = true

  /// Settings as given: none set, unless named.
  public init(seed: Seed? = nil, tries: Int? = nil, shrink: Bool = true) {
    self.seed = seed
    self.tries = tries
    self.shrink = shrink
  }

  /// Reads each setting from `environment`, where a blank value counts as not set. A value that
  /// can't be read is an error saying what was given and what to write instead.
  public init(environment: [String: String]) throws(SettingError) {
    func given(_ setting: Setting) -> String? {
      environment[setting.variable].map { $0.trimmingWhitespace() }.flatMap {
        $0.isEmpty ? nil : $0
      }
    }
    if let said = given(.seed) {
      guard let seed = Seed(parsing: said) else {
        throw SettingError(Seed.refusal(of: said, where: Setting.seed.variable))
      }
      self.seed = seed
    }
    if let said = given(.tries) {
      guard let tries = Int(said), tries >= 0 else {
        throw SettingError(
          "proptastic: \(Setting.tries.variable) is \(said), which isn't a whole number of tries.")
      }
      self.tries = tries
    }
    if let said = given(.shrink) {
      shrink = said.lowercased() != "false"
    }
  }
}

/// A setting the environment gave that proptastic can't read, with the message to show.
public struct SettingError: Error, Equatable, CustomStringConvertible {
  /// What to show: what was given, and what to write instead.
  public let description: String

  init(_ description: String) {
    self.description = description
  }
}
