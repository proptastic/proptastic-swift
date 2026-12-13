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
  case color = "COLOR"
  case commands = "COMMANDS"
  case agent = "AGENT"
  case mutant = "MUTANT"
  case redraws = "REDRAWS"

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
  /// `PROPTASTIC_COLOR`: whether what proptastic prints is in colour, `auto` unless said.
  var color = ColorChoice.auto
  /// `PROPTASTIC_COMMANDS`: which commands a failure's `rerun:` line is written in, when it's set.
  var commands: String?
  /// `PROPTASTIC_AGENT`: whether a coding agent reads what proptastic prints; off unless it says
  /// `1`, `true` or `on`.
  var agent = false
  /// `PROPTASTIC_MUTANT`: the mutant this run tests, when mutastic runs it.
  var mutant: String?
  /// `PROPTASTIC_REDRAWS`: how many times each value of a shrunk counterexample is drawn afresh
  /// to tell which mattered, 20 unless said; 0 for none (decisions 60 and 89).
  var redraws = redrawsByDefault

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
    color = try Self.color(given(.color))
    commands = given(.commands)
    agent = given(.agent).map { ["1", "true", "on"].contains($0.lowercased()) } ?? false
    mutant = given(.mutant)
    redraws = try Self.redraws(given(.redraws))
  }

  /// `PROPTASTIC_REDRAWS`' count, 20 when it's not said; anything but a whole number is refused.
  private static func redraws(_ said: String?) throws(SettingError) -> Int {
    guard let said else { return redrawsByDefault }
    guard said.allSatisfy({ ("0"..."9").contains($0) }), let count = UInt32(said) else {
      throw SettingError(
        "proptastic: \(Setting.redraws.variable) is \(said), and takes a whole number: how many "
          + "times each value is drawn afresh, or 0 for none")
    }
    return Int(count)
  }

  /// `PROPTASTIC_COLOR`'s choice, `auto` when it's not said; any other word is refused.
  private static func color(_ said: String?) throws(SettingError) -> ColorChoice {
    guard let said else { return .auto }
    guard let choice = ColorChoice(rawValue: said) else {
      throw SettingError(
        "proptastic: \(Setting.color.variable) is \(said), and takes auto, always or never: "
          + "whether what proptastic prints is in colour")
    }
    return choice
  }

  /// What `environment` says of `setting`, its spaces trimmed; nil when it's unset or blank.
  private static func given(_ setting: Setting, in environment: [String: String]) -> String? {
    let said = environment[setting.variable]?.trimmingWhitespace()
    return said?.isEmpty == false ? said : nil
  }
}

/// How many times each value of a shrunk counterexample is drawn afresh unless
/// `PROPTASTIC_REDRAWS` says (decision 89).
let redrawsByDefault = 20

/// A setting the environment gave that proptastic can't read, with the message to show.
public struct SettingError: Error, Equatable, CustomStringConvertible {
  /// What to show: what was given, and what to write instead.
  public let description: String

  init(_ description: String) {
    self.description = description
  }
}
