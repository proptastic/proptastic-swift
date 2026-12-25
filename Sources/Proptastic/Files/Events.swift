import Foundation

/// A property's last event, `proptastic.events/v1`: one JSON line in `events/<name>.json` in
/// proptastic's directory, replaced by the next run's. A property writes `property-passed`,
/// `property-failed` or, failed with no counterexample, `property-inconclusive`, each stamped with its run, 16 hex digits the test process draws once, and
/// when the property started, so a tool can tell which properties ran together (decision 61).
struct Event {
  /// The format and its major version.
  static let schema = "proptastic.events/v1"
  /// The events' folder, in proptastic's directory.
  static let folder = "events"

  /// The run's stamp: 16 hex digits drawn once in a test process, the same in every event it
  /// writes.
  static let run = hex16(.random(in: .min ... .max))

  /// `property-passed`, `property-failed` or `property-inconclusive`.
  let reason: String
  /// What every event carries: the property, the run, and when it started.
  let stamp: Stamp
  /// The event's own fields, in the order they're written.
  let fields: [(String, JSON)]

  /// What every event carries.
  struct Stamp {
    /// The property named from its outermost suite, `Outer.Inner/sortKeepsSize()`, or its test's
    /// name alone in no suite (decision 180).
    var property: String
    /// The name the test's framework shows for it, where the code gives one; written after
    /// `property` only then.
    var displayName: String?
    /// The run's stamp.
    var run = Event.run
    /// When the property started.
    var started: Date
  }

  /// The event as one JSON line: the schema and the reason first, then the stamp, then its own.
  var line: String {
    let named: [(String, JSON)] = [
      ("schema", .string(Self.schema)), ("reason", .string(reason)), ("edition", .string("swift")),
      ("property", .string(stamp.property)),
    ]
    let shown = stamp.displayName.map { shown in [("displayName", JSON.string(shown))] } ?? []
    let stamped: [(String, JSON)] = [
      ("run", .string(stamp.run)), ("started", .string(Self.written(stamp.started))),
    ]
    return JSON.object(named + shown + stamped + fields).text
  }

  /// The file the event of the property whose exact id is `property` goes to, in proptastic's
  /// directory `dir`.
  static func file(in dir: URL, of property: String) -> URL {
    dir.appendingPathComponent(folder).appendingPathComponent(Names.name(property) + ".json")
  }

  /// Writes the event as the last of the property whose exact id is `property`, in proptastic's
  /// directory `dir`, over the one before.
  func write(in dir: URL, of property: String) throws(FileError) {
    try Store.replace(Self.file(in: dir, of: property), with: line + "\n")
  }

  /// `value` as 16 lower-case hex digits.
  static func hex16(_ value: UInt64) -> String {
    let digits = String(value, radix: 16)
    return String(repeating: "0", count: 16 - digits.count) + digits
  }

  /// A moment as the events write it, in UTC to the millisecond: `2026-12-02T21:24:13.120Z`.
  static func written(_ moment: Date) -> String {
    let millis = Int((moment.timeIntervalSince1970 * 1000).rounded(.down))
    let (days, rest) = (millis.floorDivided(by: 86_400_000), millis.floorModulo(86_400_000))
    let date = civil(days)
    let seconds = rest / 1000
    let time = [seconds / 3600, seconds / 60 % 60, seconds % 60].map { padded($0, 2) }
    return "\(padded(date.year, 4))-\(padded(date.month, 2))-\(padded(date.day, 2))T"
      + time.joined(separator: ":") + ".\(padded(rest % 1000, 3))Z"
  }

  /// `number` with zeros before it up to `width` digits.
  private static func padded(_ number: Int, _ width: Int) -> String {
    let digits = String(number)
    return String(repeating: "0", count: max(0, width - digits.count)) + digits
  }

  /// The year, month and day `days` after 1970-01-01, in the proleptic Gregorian calendar
  /// (Howard Hinnant's `civil_from_days`).
  static func civil(_ days: Int) -> Day {
    let shifted = days + 719_468
    let era = shifted.floorDivided(by: 146_097)
    let dayOfEra = shifted - era * 146_097
    let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / 146_096) / 365
    let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
    let monthFromMarch = (5 * dayOfYear + 2) / 153
    let day = dayOfYear - (153 * monthFromMarch + 2) / 5 + 1
    let month = monthFromMarch < 10 ? monthFromMarch + 3 : monthFromMarch - 9
    return Day(year: yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month: month, day: day)
  }

  /// A day of the proleptic Gregorian calendar.
  struct Day: Equatable {
    var year: Int
    var month: Int
    var day: Int
  }
}

extension Int {
  /// The quotient rounded toward negative infinity.
  func floorDivided(by divisor: Int) -> Int {
    let quotient = self / divisor
    return (self % divisor < 0) ? quotient - 1 : quotient
  }

  /// The remainder of `floorDivided(by:)`, never negative for a positive divisor.
  func floorModulo(_ divisor: Int) -> Int {
    self - floorDivided(by: divisor) * divisor
  }
}
