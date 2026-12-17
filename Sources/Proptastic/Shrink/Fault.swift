/// How a try failed: what it said, and whether it threw, recorded an issue or trapped.
struct Fault: Equatable, Sendable {
  /// Where a failure came from.
  enum Kind: Equatable, Sendable {
    /// It threw an error of this type.
    case thrown(type: String)
    /// It recorded an issue, here, where Swift Testing knows the place.
    case issue(at: String?)
    /// It trapped, ending the child process it ran in, here: where the runtime said it trapped,
    /// `Swift/Array.swift:7`, or the signal it ended with (S10).
    case trapped(at: String)
  }

  let message: String
  let kind: Kind
  /// A stateful test's steps, up to the one that failed or after which an invariant broke.
  var trace: Trace?
  /// Where the check failed in the test's source, as an event's `location` says it: the issue's
  /// file by its `#fileID`, as the manifest's `at` names a file, and its line; nil where Swift
  /// Testing doesn't say, as for a thrown error.
  var location: ManifestProperty.Place?
  /// What keys it in place of its message's shape, where that shape changes with its input: an
  /// answer a model doesn't give is keyed on the model.
  var key: String?

  /// What the failure leads with: its message, then, for a step's own failure, the line that names
  /// the step, `step 3 failed: withdraw("alice", 1)` (decision 32).
  var lead: String {
    trace?.line.map { line in message + "\n" + line } ?? message
  }

  /// Whether `other` is the same failure, so shrinking keeps the one it was given and never trades
  /// it for another (E29): a broken invariant is keyed on its name, and an answer a model doesn't
  /// give on the model; a thrown error and a recorded issue never are; two thrown errors are when
  /// they're of one type and say a message of the same shape; two issues when they were recorded
  /// at the same place, or say a message of the same shape; two traps when they're at the same
  /// place. A failed step is its own failure.
  func same(_ other: Fault) -> Bool {
    let keyed = trace?.key ?? key
    let otherKeyed = other.trace?.key ?? other.key
    if keyed != nil || otherKeyed != nil { return keyed == otherKeyed }
    switch (kind, other.kind) {
    case (.thrown(let type), .thrown(let otherType)):
      return type == otherType && shape(message) == shape(other.message)
    case (.issue(let place), .issue(let otherPlace)):
      return (place != nil && place == otherPlace) || shape(message) == shape(other.message)
    case (.trapped(let place), .trapped(let otherPlace)):
      return place == otherPlace
    default:
      return false
    }
  }
}

/// `message` without the values in it, as Java takes them out: each string in double quotes
/// becomes `"…"`, each value in angle brackets `<#>`, then each number `#`. So `[3, 1]` and `[7]`
/// differ, but `3` and `7` are one shape.
func shape(_ message: String) -> String {
  numbers(angled(quoted(message)))
}

/// Each string in double quotes, its escapes inside it, as `"…"`.
private func quoted(_ message: String) -> String {
  var out = ""
  var rest = Substring(message)
  while let start = rest.firstIndex(of: "\""),
    let end = closingQuote(rest[rest.index(after: start)...])
  {
    out += rest[..<start] + "\"…\""
    rest = rest[rest.index(after: end)...]
  }
  return out + rest
}

/// The place of the quote that ends a string starting at `text`, past any escaped character.
private func closingQuote(_ text: Substring) -> Substring.Index? {
  var escaped = false
  for at in text.indices {
    let character = text[at]
    if escaped {
      escaped = false
    } else if character == "\\" {
      escaped = true
    } else if character == "\"" {
      return at
    }
  }
  return nil
}

/// Each value in angle brackets, one level of brackets inside it allowed, as `<#>`.
private func angled(_ message: String) -> String {
  var out = ""
  var rest = Substring(message)
  while let start = rest.firstIndex(of: "<") {
    out += rest[..<start]
    let inside = rest[rest.index(after: start)...]
    if let end = closingAngle(inside) {
      out += "<#>"
      rest = rest[rest.index(after: end)...]
    } else {
      out += "<"
      rest = inside
    }
  }
  return out + rest
}

/// The place of the `>` that closes an angled value starting at `text`, if it has one: no `<`
/// inside it but those of one level of brackets of its own.
private func closingAngle(_ text: Substring) -> Substring.Index? {
  var inner = false
  for at in text.indices {
    switch (text[at], inner) {
    case ("<", false): inner = true
    case (">", true): inner = false
    case ("<", true): return nil
    case (">", false): return at
    default: break
    }
  }
  return nil
}

/// Each number, a sign and a fraction with it, as `#`.
private func numbers(_ message: String) -> String {
  let characters = Array(message)
  func digits(_ from: Int) -> Int {
    characters[min(from, characters.count)...].prefix { character in character.isASCIIDigit }.count
  }
  var out = ""
  var at = 0
  while at < characters.count {
    let signed = characters[at] == "-" ? 1 : 0
    let whole = digits(at + signed)
    if whole == 0 {
      out.append(characters[at])
      at += 1
      continue
    }
    at += signed + whole
    if at < characters.count && characters[at] == ".", digits(at + 1) > 0 {
      at += 1 + digits(at + 1)
    }
    out += "#"
  }
  return out
}

extension Character {
  /// Whether it's one of `0` to `9`.
  var isASCIIDigit: Bool { isASCII && isNumber }
}
