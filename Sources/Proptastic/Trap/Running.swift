import Foundation

/// Which try a property is running, written before it runs, so a try that traps and ends the
/// process (S10) can be found and replayed by the next run: a pinned example, counted from 1; a
/// random try, by the seed its tries are drawn from and its index among them, as a seed's tries
/// are deterministic; a try of a coverage-guided search, by its choices, the search's seed and its
/// number in the search, from 1, as a crash in a search is a find `fuzz` reports with them; or the
/// choices of an input that isn't one of those, a saved counterexample's or a candidate's while
/// shrinking.
enum Trying: Equatable, Sendable {
  case example(Int)
  case random(seed: Seed, index: Int)
  case searched(seed: Seed, number: Int, choices: Choices)
  case choices(Choices)
}

/// A property's running file, in `running/<name>.txt` in proptastic's directory: the try it's
/// running, where its `forAll(…)` is, and, once the signal handler has written it, that the try
/// trapped. A line each, every line ended by a line feed:
///
///     at=SumTests/SumTests.swift:12
///     seed=0x5eed
///     try=3
///     crashed
///
/// A try is `example=` and its number, `seed=` and `try=`, `search=`, `try=` and `choices=`, or
/// `choices=` and their text. A property that ends its run deletes its file, so a file left without `crashed` was a try running
/// beside one that trapped, or in a process killed otherwise: it isn't replayed.
struct Running: Equatable, Sendable {
  /// Where the property's `forAll(…)` is, `fileID:line`: which of a test's properties it is.
  var at: String
  var trying: Trying
  /// Whether the try trapped.
  var crashed = false

  /// The running folder, in proptastic's directory.
  static let folder = "running"

  /// What the signal handler writes after the text, as it is.
  static let crashedLine = "crashed\n"

  /// The file's text, without the `crashed` line the handler adds.
  var text: String {
    let tried =
      switch trying {
      case .example(let number): "example=\(number)\n"
      case .random(let seed, let index): "seed=\(seed)\ntry=\(index)\n"
      case .searched(let seed, let number, let choices):
        "search=\(seed)\ntry=\(number)\nchoices=\(choices)\n"
      case .choices(let choices): "choices=\(choices)\n"
      }
    return "at=\(at)\n" + tried + (crashed ? Self.crashedLine : "")
  }
}

extension Running {
  /// A running file's text; nil for one that doesn't say both where and which try.
  init?(parsing text: String) {
    var said: [Substring: Substring] = [:]
    var crashed = false
    for line in text.lines {
      if line == "crashed" { crashed = true }
      guard let equals = line.firstIndex(of: "=") else { continue }
      said[line[..<equals]] = line[line.index(after: equals)...]
    }
    guard let at = said["at"], let trying = Self.trying(said) else { return nil }
    self.init(at: String(at), trying: trying, crashed: crashed)
  }

  /// The try `said` names, nil when it names none whole.
  private static func trying(_ said: [Substring: Substring]) -> Trying? {
    if let number = said["example"].flatMap({ Int($0) }) { return .example(number) }
    if let search = said["search"] { return searched(search, said) }
    if let choices = said["choices"].flatMap({ try? Choices(parsing: String($0)) }) {
      return .choices(choices)
    }
    guard let seed = said["seed"].flatMap({ Seed(parsing: String($0)) }),
      let index = said["try"].flatMap({ Int($0) })
    else { return nil }
    return .random(seed: seed, index: index)
  }

  /// The try of a search from the seed `search` that `said` names, nil when it names none whole.
  private static func searched(_ search: Substring, _ said: [Substring: Substring]) -> Trying? {
    guard let seed = Seed(parsing: String(search)),
      let number = said["try"].flatMap({ Int($0) }),
      let choices = said["choices"].flatMap({ try? Choices(parsing: String($0)) })
    else { return nil }
    return .searched(seed: seed, number: number, choices: choices)
  }
}
