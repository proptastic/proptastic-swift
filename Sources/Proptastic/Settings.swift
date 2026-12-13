/// A setting proptastic reads, by its environment variable, the same name in every edition
/// (the contract's `settings`). Swift reads the environment only: no other way to set one (E1).
public enum Setting: String, CaseIterable, Sendable {
  case seed = "SEED"
  case tries = "TRIES"
  case shrink = "SHRINK"
  case dir = "DIR"
  case events = "EVENTS"
  case replay = "REPLAY"
  case corpus = "CORPUS"
  case corpusRecord = "CORPUS_RECORD"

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
  /// `PROPTASTIC_DIR`: where counterexamples, events and the manifest go, when it's set; else
  /// `.build/proptastic` in the package's root.
  public var dir: String?
  /// `PROPTASTIC_EVENTS`: whether each property writes its event and its manifest line, on
  /// unless it says `false`, as a mutant's run does (decision 25).
  public var events = true
  /// `PROPTASTIC_REPLAY`: whether the counterexample a property's last run saved is tried first,
  /// and saved; on unless it says `false`.
  public var replay = true
  /// `PROPTASTIC_CORPUS`: the corpus's folder, when it's set; `off` keeps none. Else
  /// `.proptastic/corpus` in the package's root.
  public var corpus: String?
  /// `PROPTASTIC_CORPUS_RECORD`: whether each failing input is added to the corpus; off unless it
  /// says `true`.
  public var corpusRecord = false

  /// Settings as given: none set, unless named.
  public init(seed: Seed? = nil, tries: Int? = nil, shrink: Bool = true) {
    self.seed = seed
    self.tries = tries
    self.shrink = shrink
  }

  /// Reads each setting from `environment`, where a blank value counts as not set. A value that
  /// can't be read is an error saying what was given and what to write instead.
  public init(environment: [String: String]) throws(SettingError) {
    let given = { (setting: Setting) in Self.given(setting, in: environment) }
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
    shrink = given(.shrink)?.lowercased() != "false"
    dir = given(.dir)
    events = given(.events)?.lowercased() != "false"
    replay = given(.replay)?.lowercased() != "false"
    corpus = given(.corpus)
    corpusRecord = given(.corpusRecord)?.lowercased() == "true"
  }

  /// What `environment` says of `setting`, its spaces trimmed; nil when it's unset or blank.
  private static func given(_ setting: Setting, in environment: [String: String]) -> String? {
    let said = environment[setting.variable]?.trimmingWhitespace()
    return said?.isEmpty == false ? said : nil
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
