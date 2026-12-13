import Foundation

/// A saved counterexample: the one a property's last run saved, in
/// `counterexamples/<name>.txt` in proptastic's directory, replayed first next time and deleted
/// once the property passes. Its file, a line each, every line ended by a line feed:
///
///     id=c4f1a2b9e
///     seed=2192184830180269574
///     choices=1/1 0/4294967295 0/1
///
/// then `tzdb=` when it drew a value in a region zone (decision 91). The seed is written signed,
/// as Java's `long` prints it. The id is made when the counterexample is first saved, and kept from
/// then on (decision 67). A file whose `id=` isn't one, whose choices break their grammar, or that
/// has a `format=` line is refused, as if none were saved.
struct Counterexample: Equatable {
  /// Its id as the file holds it; nil in a file from before ids.
  var id: String?
  /// The seed of the run that found it.
  var seed: UInt64
  /// The choices that replay it.
  var choices: Choices
  /// The version of the tz database its region zones' rules came from; nil when it drew none.
  var tzdb: String?

  /// The counterexamples' folder, in proptastic's directory.
  static let folder = "counterexamples"

  /// The file of the property whose exact id is `property`, in proptastic's directory `dir`.
  static func file(in dir: URL, of property: String) -> URL {
    dir.appendingPathComponent(folder).appendingPathComponent(Names.name(property) + ".txt")
  }

  /// Its id: the one the file holds, else decision 52's for `property`, from its choices' text as
  /// the file wrote it.
  func id(of property: String) -> String {
    id ?? Names.counterexampleID(of: property, choices.text)
  }

  /// The file's text: `id=`, `seed=` and `choices=`, then `tzdb=` when there's one.
  func text(id: String) -> String {
    let tzdb = self.tzdb.map { "tzdb=\($0)\n" } ?? ""
    return "id=\(id)\nseed=\(Int64(bitPattern: seed))\nchoices=\(choices)\n\(tzdb)"
  }
}

extension Counterexample {
  /// A counterexample file's text. A line feed ends each line, and a carriage return before it is
  /// taken too; a line it doesn't know is skipped. What isn't a counterexample is said.
  init(parsing text: String) throws(FileError.Problem) {
    var id: String?
    var seed: UInt64?
    var choices: Choices?
    var tzdb: String?
    for line in text.lines {
      guard let equals = line.firstIndex(of: "=") else { continue }
      let said = line[line.index(after: equals)...]
      switch line[..<equals] {
      case "id": id = try Self.id(said)
      case "seed": seed = try Self.seed(said)
      case "choices":
        do { choices = try Choices(parsing: String(said)) } catch {
          throw FileError.Problem(error.description)
        }
      case "tzdb": tzdb = String(said)
      case "format":
        throw FileError.Problem(
          "`format=\(said)` is a later form of a counterexample's file than this proptastic reads")
      default: continue
      }
    }
    guard let seed, let choices else {
      throw FileError.Problem("isn't a counterexample: it needs a seed= and a choices= line")
    }
    self.init(id: id, seed: seed, choices: choices, tzdb: tzdb)
  }

  private static func id(_ said: Substring) throws(FileError.Problem) -> String {
    guard Names.isCounterexampleID(said) else {
      throw FileError.Problem(
        "`id=\(said)` isn't a counterexample's id, a c and eight lower-case hex digits")
    }
    return String(said)
  }

  /// A seed as the file writes it, a signed decimal as Java's `long` prints it, or unsigned:
  /// ASCII digits after an optional `-`, never a `+`.
  private static func seed(_ said: Substring) throws(FileError.Problem) -> UInt64 {
    let digits = said.hasPrefix("-") ? said.dropFirst() : said
    let plain = !digits.isEmpty && digits.allSatisfy { ("0"..."9").contains($0) }
    guard plain, let seed = UInt64(said) ?? Int64(said).map(UInt64.init(bitPattern:)) else {
      throw FileError.Problem("`seed=\(said)` isn't a seed, a 64-bit number")
    }
    return seed
  }
}

extension FileError {
  /// What's wrong with a file's text, before it's known which file.
  struct Problem: Error, Equatable {
    let description: String

    init(_ description: String) {
      self.description = description
    }
  }
}

/// The counterexamples one property saves, in proptastic's directory.
struct Counterexamples {
  /// proptastic's directory.
  let dir: URL
  /// The property's exact id, which names its file.
  let property: String

  /// Its file.
  var file: URL { Counterexample.file(in: dir, of: property) }

  /// The counterexample saved, nil when there's none; a file refused is an error.
  func saved() throws(FileError) -> Counterexample? {
    guard let text = try Store.read(file) else { return nil }
    do {
      return try Counterexample(parsing: text)
    } catch {
      throw FileError(file, error.description)
    }
  }

  /// The id a counterexample with `choices` has: the one its saved file holds when that file's
  /// choices are these, value for value, else a new one.
  func id(of choices: Choices) -> String {
    let saved = (try? self.saved()).flatMap { $0 }
    if let saved, saved.choices.choices.map(\.value) == choices.choices.map(\.value) {
      return saved.id(of: property)
    }
    return Names.counterexampleID(of: property, choices.description)
  }

  /// Saves `counterexample` over the one saved before, with that one's id when it holds the same
  /// choices, else a new one: its id.
  @discardableResult
  func save(_ counterexample: Counterexample) throws(FileError) -> String {
    let id = id(of: counterexample.choices)
    try Store.replace(file, with: counterexample.text(id: id))
    return id
  }

  /// Deletes the counterexample saved, once the property passes: none there is no error.
  func delete() throws(FileError) {
    try Store.delete(file)
  }
}
