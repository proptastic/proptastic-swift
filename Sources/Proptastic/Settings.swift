/// A setting proptastic reads, by its environment variable, the same name in every edition. Swift reads the environment only: no other way to set one.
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
  case numbers = "NUMBERS"
  case commands = "COMMANDS"
  case agent = "AGENT"
  case explain = "EXPLAIN"
  case mutant = "MUTANT"
  case redraws = "REDRAWS"
  case models = "MODELS"
  case budget = "BUDGET"
  case fuzzKeep = "FUZZ_KEEP"
  case tlc = "TLC"
  case statistics = "STATISTICS"
  case certainty = "CERTAINTY"
  case incomplete = "INCOMPLETE"
  case profile = "PROFILE"
  case log = "LOG"
  case corpusMatrix = "CORPUS_MATRIX"
  case corpusRekey = "CORPUS_REKEY"
  case modelUnavailableSkip = "MODEL_UNAVAILABLE_SKIP"
  case tokens = "TOKENS"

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
  /// `PROPTASTIC_EVENTS`: whether each property writes its event and its manifest line, on unless
  /// it says `false`, as a mutant's run does.
  public var events = true
  /// `PROPTASTIC_REPLAY`: whether the counterexample a property's last run saved is tried first,
  /// and saved; on unless it says `false`.
  public var replay = true
  /// The one input to run, in place of every other, when `PROPTASTIC_REPLAY` is a replay token
  /// (decision 226).
  var token: Token?
  /// `PROPTASTIC_TOKENS`: whether every failure on an input prints its replay token; off unless it
  /// says `1`, `true` or `on`.
  var tokens = false
  /// `PROPTASTIC_CORPUS`: the corpus's folder, when it's set; `off` keeps none. Else
  /// `.proptastic/corpus` in the package's root.
  public var corpus: String?
  /// `PROPTASTIC_CORPUS_RECORD`: whether each failing input is added to the corpus; as it says,
  /// `true` or not, else on in the `nightly` profile only.
  public var corpusRecord = false
  /// `PROPTASTIC_PROFILE`: how much a run spends, `local` unless said.
  var profile = Profile.local
  /// `PROPTASTIC_COLOR`: whether what proptastic prints is in colour, `auto` unless said.
  var color = ColorChoice.auto
  /// `PROPTASTIC_NUMBERS`: whether a whole number at its type's bound or near a power of two is
  /// written by name or in hex, `named`, the default, or in `decimal` as any other (decision 206).
  var namesNumbers = true
  /// `PROPTASTIC_COMMANDS`: which commands a failure's `rerun:` line is written in, when it's set.
  var commands: String?
  /// `PROPTASTIC_AGENT`: whether a coding agent reads what proptastic prints; off unless it says
  /// `1`, `true` or `on`.
  var agent = false
  /// `PROPTASTIC_EXPLAIN`: whether a pass's `how sure:` line is followed by its long form; off
  /// unless it says `1`, `true` or `on` (decision 41).
  var explain = false
  /// `PROPTASTIC_MUTANT`: the mutant this run tests, when mutastic runs it.
  var mutant: String?
  /// `PROPTASTIC_REDRAWS`: how many times each value of a shrunk counterexample is drawn afresh
  /// to tell which mattered, 20 unless said; 0 for none (decisions 60 and 89).
  var redraws = redrawsByDefault
  /// `PROPTASTIC_MODELS`: where a model named without a path is, when it's set; else `models` in
  /// the package's root (decision 36).
  var models: String?
  /// `PROPTASTIC_TLC`: TLC's `tla2tools.jar`, which says which invariants of a spec a failure's
  /// state keeps, when it's set (decision 34).
  var tlc: String?
  /// `PROPTASTIC_BUDGET`: the most time a property may spend trying, when it's set. A run's tries
  /// stop once it's past, and a coverage-guided search runs for it (decision 131).
  var budget: Duration?
  /// `PROPTASTIC_FUZZ_KEEP`: the most inputs a coverage-guided search keeps for a property in
  /// `.proptastic/fuzz/`, 1,000 unless said; 0 keeps none (decision 99).
  var fuzzKeep = 1_000
  /// `PROPTASTIC_MODEL_UNAVAILABLE_SKIP`: whether a property whose Lean model can't start is
  /// skipped rather than failed, `on` or `off`; on unless said, but off where `CI` is set, so a
  /// pipeline can't go green with a model unchecked (decision 179).
  var modelUnavailableSkips = true
  /// `PROPTASTIC_STATISTICS`: whether a pass prints what `classify` counted and the sizes drawn;
  /// off unless it says `1`, `true` or `on`.
  var statistics = false
  /// `PROPTASTIC_CERTAINTY`: the most chance `require` may be wrong about a label, `1e-9` unless
  /// said (decision 107).
  var certainty = certaintyByDefault
  /// `PROPTASTIC_INCOMPLETE`: whether a label `require` can't tell fails the property, `fail`, or
  /// is reported on its pass, `report`, the default.
  var incompleteFails = false
  /// `PROPTASTIC_LOG`: the file each property run appends a tab-separated line to, when it's set,
  /// for a measuring run to read.
  var log: String?
  /// `PROPTASTIC_CORPUS_MATRIX`: the file a mutant's run appends whether each corpus entry caught
  /// the mutant to, when it's set with `PROPTASTIC_MUTANT`: mutastic's record, which `proptastic
  /// corpus --prune` keeps a minimal cover from (decision 58).
  var corpusMatrix: String?
  /// `PROPTASTIC_CORPUS_REKEY`: whether each stale corpus entry whose choices still decode the
  /// same under the domains as they are now is written again under them; as it says, `true` or
  /// not. `proptastic corpus --prune` sets it (decision 58).
  var corpusRekey = false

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
    (seed, tries) = try Self.started(given(.seed), given(.tries))
    shrink = given(.shrink)?.lowercased() != "false"
    dir = given(.dir)
    events = given(.events)?.lowercased() != "false"
    corpus = given(.corpus)
    profile = try Self.profile(given(.profile))
    corpusRecord = given(.corpusRecord).map { $0.lowercased() == "true" } ?? (profile == .nightly)
    color = try Self.color(given(.color))
    namesNumbers = try Self.namesNumbers(given(.numbers))
    commands = given(.commands)
    agent = Self.on(given(.agent))
    explain = Self.on(given(.explain))
    statistics = Self.on(given(.statistics))
    mutant = given(.mutant)
    models = given(.models)
    tlc = given(.tlc)
    modelUnavailableSkips = try Self.skipsUnstarted(
      given(.modelUnavailableSkip), ci: environment["CI"])
    // A search is what `fuzz` asked this process for, whatever its environment holds.
    let searches = environment[Search.Arming.variable]?.trimmingWhitespace().isEmpty == false
    try readReplaying(given, searches: searches)
    readMeasuring(given)
    try readCounts(given)
  }

  /// Reads what `PROPTASTIC_REPLAY` and `PROPTASTIC_TOKENS` say. A token cut short is refused, as
  /// it would be another input's; one beside a search isn't replayed.
  private mutating func readReplaying(
    _ given: (Setting) -> String?, searches: Bool
  ) throws(SettingError) {
    tokens = Self.on(given(.tokens))
    guard let said = given(.replay) else { return }
    replay = said.lowercased() != "false"
    guard Token.looksLike(said) else { return }
    guard let read = Token(parsing: said) else {
      throw SettingError(
        "proptastic: \(Setting.replay.variable) is \(said), which isn't a whole replay token: copy "
          + "all of it from the failure's replay line, pt1_ and what follows")
    }
    token = searches ? nil : read
  }

  /// Reads what a measuring run and `corpus --prune` set, as `given` says them.
  private mutating func readMeasuring(_ given: (Setting) -> String?) {
    log = given(.log)
    corpusMatrix = given(.corpusMatrix)
    corpusRekey = given(.corpusRekey)?.lowercased() == "true"
  }

  /// Reads the counts and the budget the explain phase and a search take, as `given` says them.
  private mutating func readCounts(_ given: (Setting) -> String?) throws(SettingError) {
    redraws = try Self.redraws(given(.redraws))
    (budget, fuzzKeep) = try Self.searching(given(.budget), given(.fuzzKeep))
    (certainty, incompleteFails) = try Self.coverage(given(.certainty), given(.incomplete))
  }

  /// Whether a switch is on: `1`, `true` or `on`, in any case.
  private static func on(_ said: String?) -> Bool {
    said.map { ["1", "true", "on"].contains($0.lowercased()) } ?? false
  }

  /// `PROPTASTIC_CERTAINTY`'s chance, above 0 and at most 0.05, `1e-9` when it's not said, and
  /// whether `PROPTASTIC_INCOMPLETE` says `fail` or `report`: how `require` judges. Anything else
  /// is refused.
  private static func coverage(_ certainty: String?, _ incomplete: String?) throws(SettingError)
    -> (Double, Bool)
  {
    var chance = certaintyByDefault
    if let certainty {
      guard let read = Double(certainty), read > 0, read <= 0.05 else {
        throw SettingError(
          "proptastic: \(Setting.certainty.variable) is \(certainty), and takes a chance above 0 "
            + "and at most 0.05: how often a require call may be wrong, such as 1e-9")
      }
      chance = read
    }
    guard let incomplete else { return (chance, false) }
    guard ["report", "fail"].contains(incomplete) else {
      throw SettingError(
        "proptastic: \(Setting.incomplete.variable) is \(incomplete), and takes report or fail: "
          + "what a property does with a share require can't tell")
    }
    return (chance, incomplete == "fail")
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

  /// `PROPTASTIC_SEED`'s seed and `PROPTASTIC_TRIES`' count, each nil when it's not said: how
  /// the tries start. Anything else is refused, saying what was given and what to write instead.
  private static func started(_ seed: String?, _ tries: String?) throws(SettingError) -> (
    Seed?, Int?
  ) {
    var started: (seed: Seed?, tries: Int?) = (nil, nil)
    if let seed {
      guard let read = Seed(parsing: seed) else {
        throw SettingError(seed: seed)
      }
      started.seed = read
    }
    if let tries {
      guard let read = Int(tries), read >= 0 else {
        throw SettingError(
          "proptastic: \(Setting.tries.variable) is \(tries), which isn't a whole number of tries.")
      }
      started.tries = read
    }
    return started
  }

  /// `PROPTASTIC_BUDGET`'s duration, nil when it's not said, and `PROPTASTIC_FUZZ_KEEP`'s count,
  /// 1,000 when it's not said: what a search reads. Anything else is refused.
  private static func searching(_ budget: String?, _ keep: String?) throws(SettingError) -> (
    Duration?, Int
  ) {
    var duration: Duration?
    if let budget {
      guard let read = Self.duration(budget) else {
        throw SettingError(
          "proptastic: \(Setting.budget.variable) is \(budget), and takes a duration: 500ms, 2s, "
            + "1m, 1h or PT2S: the most time a property may spend trying")
      }
      duration = read
    }
    var count = 1_000
    if let keep {
      guard let read = Choices.number(Substring(keep)).flatMap(Int.init(exactly:)) else {
        throw SettingError(
          "proptastic: \(Setting.fuzzKeep.variable) is \(keep), and takes a whole number, 0 "
            + "keeping none: the most inputs a search keeps for a property")
      }
      count = read
    }
    return (duration, count)
  }

  /// `500ms`, `2s`, `1m` or `1h`, ASCII digits and a unit, or ISO-8601's `PT2S` as Java reads it
  /// (`ISODuration`); nil for anything else, or too long to count in milliseconds.
  static func duration(_ said: String) -> Duration? {
    let units: [(suffix: String, milliseconds: Int64)] = [
      ("ms", 1), ("s", 1_000), ("m", 60_000), ("h", 3_600_000),
    ]
    guard let unit = units.first(where: { said.hasSuffix($0.suffix) }),
      let number = Choices.number(said.dropLast(unit.suffix.count)).flatMap(Int64.init(exactly:))
    else { return ISODuration.read(said) }
    let (milliseconds, overflow) = number.multipliedReportingOverflow(by: unit.milliseconds)
    return overflow ? nil : .milliseconds(milliseconds)
  }

  /// Whether a Lean model that can't start skips its property, as `PROPTASTIC_MODEL_UNAVAILABLE_SKIP`
  /// says, `on` or `off`; when it's not said, unless `ci`, the `CI` variable, is set. Any other
  /// word is refused.
  static func skipsUnstarted(_ said: String?, ci: String?) throws(SettingError) -> Bool {
    switch said {
    case nil: return ci?.isEmpty ?? true
    case "on": return true
    case "off": return false
    case let said?:
      throw SettingError(
        "proptastic: \(Setting.modelUnavailableSkip.variable) is \(said), and takes on or off: "
          + "whether a property whose Lean model can't start is skipped")
    }
  }

  /// The tries a property whose chain asks for `chain` makes: `PROPTASTIC_TRIES` over the
  /// profile's, which are the chain's, or 10 times the chain's in `nightly`.
  func tries(chain: Int) -> Int {
    if let tries { return tries }
    switch profile {
    case .local, .pr: return chain
    case .nightly:
      let (tries, overflow) = chain.multipliedReportingOverflow(by: Profile.nightlyFactor)
      return overflow ? .max : tries
    }
  }

  /// `PROPTASTIC_PROFILE`'s profile, `local` when it's not said, in any case; any other word is
  /// refused.
  private static func profile(_ said: String?) throws(SettingError) -> Profile {
    guard let said else { return .local }
    guard let profile = Profile(rawValue: said.lowercased()) else {
      throw SettingError(
        "proptastic: \(Setting.profile.variable) is \(said), and takes local, pr or nightly: how "
          + "much a run spends")
    }
    return profile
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

  /// Whether `PROPTASTIC_NUMBERS` says `named`, as when it's not said, or `decimal`; any other word
  /// is refused.
  private static func namesNumbers(_ said: String?) throws(SettingError) -> Bool {
    guard let said, said != "named" else { return true }
    guard said == "decimal" else {
      throw SettingError(
        "proptastic: \(Setting.numbers.variable) is \(said), and takes named or decimal: how a "
          + "failure writes a whole number at its type's bound or near a power of two")
    }
    return false
  }

  /// What `environment` says of `setting`, its spaces trimmed; nil when it's unset or blank.
  static func given(_ setting: Setting, in environment: [String: String]) -> String? {
    let said = environment[setting.variable]?.trimmingWhitespace()
    return said?.isEmpty == false ? said : nil
  }
}

/// The most chance `require` may be wrong about a label unless `PROPTASTIC_CERTAINTY` says
/// (decision 107).
let certaintyByDefault = 1e-9

/// How much a run spends, set from outside so one setting changes a whole suite: `local` makes
/// each property's tries, corpus entries among them; `pr` runs every corpus entry, then each
/// property's tries, so what was found before never takes the place of a new input; `nightly`
/// makes 10 times each property's tries, and adds each counterexample to the corpus, so a long
/// run's finds make the short runs better.
enum Profile: String, Sendable {
  case local, pr, nightly

  /// How many times a property's tries `nightly` makes.
  static let nightlyFactor = 10
}

/// The tries a property makes unless its chain or `PROPTASTIC_TRIES` says.
let triesByDefault = 100

/// A stateful property's tries for each step it can take, unless its chain or `PROPTASTIC_TRIES`
/// says (decision 185): a bug needs its steps in an order, and the tries that takes grow with the
/// steps there are to pick from.
let triesForEachStep = 500

/// The fewest tries a stateful property makes unless it says, however few its steps.
let statefulTriesAtLeast = 1_000

/// The tries a stateful property with `steps` steps to pick from makes unless it says: 500 for
/// each, and at least 1,000 (decision 185).
func statefulTries(steps: Int) -> Int {
  max(statefulTriesAtLeast, triesForEachStep * steps)
}

/// How many times each value of a shrunk counterexample is drawn afresh unless
/// `PROPTASTIC_REDRAWS` says (decision 89).
let redrawsByDefault = 20

/// A setting the environment gave that proptastic can't read, with the message to show.
public struct SettingError: Error, Equatable, CustomStringConvertible {
  /// What to show: what was given, and what to write instead.
  public let description: String
  /// What `PROPTASTIC_SEED` said, where it's the seed that was refused: so a run that knows its
  /// test can say the line that runs it again with the seed meant.
  let seed: String?

  init(_ description: String) {
    self.description = description
    seed = nil
  }

  /// `PROPTASTIC_SEED`'s refusal of `said`.
  init(seed said: String) {
    description = Seed.refusal(of: said, where: Setting.seed.variable)
    seed = said
  }

  /// What to show, the seed's refusal with the line `rerun` writes for the seed meant, where it
  /// writes one.
  func said(rerun: (String) -> String?) -> String {
    seed.map { said in Seed.refusal(of: said, where: Setting.seed.variable, rerun: rerun) }
      ?? description
  }
}

/// ISO-8601's durations, `PT2S` or `PT1M30S`, as Java's `Duration.parse` reads them, so a budget
/// one edition takes, the others take: days, hours, minutes and seconds, in that order and each a
/// whole number, signed or not, the seconds to nine decimals after a `.` or `,`; the whole signed
/// or not, its letters in either case. Below zero, where Java's would end a run before its first
/// try, or too long to count in milliseconds, it's no budget.
enum ISODuration {
  /// What `said` lasts; nil when it isn't such a duration, or is below zero or too long.
  static func read(_ said: String) -> Duration? {
    let form =
      #/
      (?<sign>[-+]?) [Pp]
      (?: (?<days>[-+]?[0-9]+) [Dd] )?
      (?<time> [Tt]
        (?: (?<hours>[-+]?[0-9]+) [Hh] )?
        (?: (?<minutes>[-+]?[0-9]+) [Mm] )?
        (?: (?<seconds>[-+]?[0-9]+) (?: [.,] (?<fraction>[0-9]{0,9}) )? [Ss] )?
      )?
      /#
    guard let parts = said.wholeMatch(of: form)?.output,
      parts.days != nil || parts.time != nil,
      parts.time == nil || parts.hours != nil || parts.minutes != nil || parts.seconds != nil,
      let seconds = Self.seconds([
        (parts.days, 86_400), (parts.hours, 3_600), (parts.minutes, 60), (parts.seconds, 1),
      ])
    else { return nil }
    let lasts =
      Duration.seconds(seconds)
      + .nanoseconds(Self.nanoseconds(parts.fraction, negative: parts.seconds?.first == "-"))
    let duration = parts.sign == "-" ? .zero - lasts : lasts
    return duration >= .zero && duration <= .milliseconds(Int64.max) ? duration : nil
  }

  /// The seconds the parts say, each a count of its `unit` of seconds; nil where a count, or the
  /// sum, is past what 64 bits hold, as Java's are.
  private static func seconds(_ parts: [(said: Substring?, unit: Int64)]) -> Int64? {
    var total: Int64 = 0
    for part in parts {
      guard let said = part.said else { continue }
      guard let count = Int64(said) else { return nil }
      let (seconds, past) = count.multipliedReportingOverflow(by: part.unit)
      let (sum, over) = total.addingReportingOverflow(seconds)
      guard !past, !over else { return nil }
      total = sum
    }
    return total
  }

  /// The nanoseconds a fraction of a second says, its digits to the right of the point; below
  /// zero where the seconds are, as Java reads `PT-0.5S`.
  private static func nanoseconds(_ fraction: Substring?, negative: Bool) -> Int64 {
    var nanoseconds: Int64 = 0
    var place: Int64 = 100_000_000
    for digit in (fraction ?? "").unicodeScalars {
      nanoseconds += Int64(digit.value - ("0" as Unicode.Scalar).value) * place
      place /= 10
    }
    return negative ? -nanoseconds : nanoseconds
  }
}
