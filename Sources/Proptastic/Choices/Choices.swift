/// One choice: its value, and the largest value it could take. Every value a domain draws is
/// made of choices, and the same choices draw the same value in every edition.
package struct Choice: Hashable, Sendable {
  var value: UInt64
  var bound: UInt64
}

/// A choice sequence as the library's files write it: each choice its value and the bound it was
/// drawn under, unsigned, one space apart, `1/1 124/255 0/1`. A counterexample file's and a
/// corpus entry's `choices=` line hold one; replaying it gives the same input. The text is the
/// contract's (`counterexamples.choices`), pinned as a grammar:
///
///     choices = [ choice *( SP choice ) ]
///     choice  = number [ "/" number ]
///     number  = "0" / %x31-39 *%x30-39   ; unsigned, at most 18446744073709551615
///
/// ASCII digits only, no sign, no leading zero, exactly one space between choices and none around
/// them. A value alone, `7`, is read as bound 2^64-1, any value, and written with it. Anything else
/// is refused rather than guessed at.
struct Choices: Hashable, Sendable, CustomStringConvertible {
  /// The text as the file wrote it: what a counterexample's id and a corpus entry's name are
  /// worked from, never written again from the numbers. Choices a run drew have the text a writer
  /// writes, written only when it's asked for: every try has choices, and few reach a file.
  var text: String { read ?? description }
  let choices: [Choice]
  /// The text they were read from; nil for choices a run drew.
  private let read: String?

  /// Choices a run drew.
  init(_ choices: [Choice]) {
    self.choices = choices
    read = nil
  }

  /// Reads `text`, exactly as a `choices=` line holds it after the `=`; what breaks the grammar
  /// is said.
  init(parsing text: String) throws(ChoicesError) {
    var read: [Choice] = []
    if !text.isEmpty {
      for word in text.split(separator: " ", omittingEmptySubsequences: false) {
        read.append(try Self.choice(word, in: text))
      }
    }
    self.read = text
    choices = read
  }

  /// The same choices, written the same: `7` and `7/18446744073709551615` are one choice in two
  /// texts, which name two files.
  static func == (one: Choices, other: Choices) -> Bool {
    one.choices == other.choices && (one.read == other.read || one.text == other.text)
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(choices)
  }

  /// The text a writer writes: each choice as its value, a slash and its bound, one space apart.
  var description: String { Self.written(choices) }

  private static func written(_ choices: [Choice]) -> String {
    choices.map { "\($0.value)/\($0.bound)" }.joined(separator: " ")
  }

  private static func choice(_ word: Substring, in text: String) throws(ChoicesError) -> Choice {
    guard !word.isEmpty else {
      throw ChoicesError(
        "`\(text)` has a space too many: choices are one space apart, with none before the first "
          + "or after the last")
    }
    let parts = word.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
    guard let value = number(parts[0]), let bound = parts.count == 1 ? .max : number(parts[1])
    else {
      throw ChoicesError("`\(word)` isn't a choice, which is a value and its bound, as `124/255`")
    }
    return Choice(value: value, bound: bound)
  }

  /// `0`, or ASCII digits without a leading zero, that fit in 64 bits.
  static func number(_ digits: Substring) -> UInt64? {
    let plain =
      !digits.isEmpty && digits.allSatisfy { ("0"..."9").contains($0) }
      && (digits == "0" || digits.first != "0")
    return plain ? UInt64(digits) : nil
  }
}

/// Choices' text that breaks the grammar, with what's wrong.
struct ChoicesError: Error, Equatable, CustomStringConvertible {
  let description: String

  init(_ description: String) {
    self.description = description
  }
}
