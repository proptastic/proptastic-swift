extension Strings {
  /// Strings a regular expression matches in full, in Swift's `Regex` syntax:
  /// `strings().matching(#"[A-Z]{3}-\d{4}"#)`. Each alternative is as likely as another, the first
  /// the simplest; a repeat is its least and about 7 more, at most 100 more when it has no most;
  /// each character is as likely as another its class holds, the simplest first in strings' order,
  /// while the class holds at most 4,096, and a class that holds most of Unicode, such as `.`,
  /// leans as `strings()` does. So a counterexample shrinks to the first alternative, the fewest
  /// repeats and the plainest characters: `"AAA-0000"`.
  ///
  /// A string is drawn a Unicode scalar at a time, so each draw is checked with `wholeMatch` a
  /// scalar at a time, `.matchingSemantics(.unicodeScalar)`: `.` and a class match one scalar, and
  /// `\d`, `\w` and `\s` are as `Regex` reads them there. A part that limits a match without
  /// drawing a character (a lookaround, a back reference, a boundary, a flag, an operation on
  /// classes, a Unicode property) is refused, naming it, and an expression `Regex` can't compile
  /// with its own reason (decision 42). The regex sets the length and the characters, so call it
  /// on `strings()` alone.
  ///
  /// ```swift
  /// await forAll(strings().matching(#"[A-Z]{3}-\d{4}"#)).check { code in
  ///   #expect(code.count == 8)
  /// }
  /// ```
  public func matching(_ regex: String) -> Matching {
    guard self == strings() else {
      return Matching(
        regex,
        refusal: refusal
          ?? "proptastic: matching() sets a string's length and characters itself: call it on "
          + "strings() alone.")
    }
    return Matching(regex)
  }
}

/// Strings a regular expression matches in full: made by `strings().matching(…)`. Each
/// alternative, repeat and character is one choice, so a counterexample shrinks as any other draw
/// does: to the first alternative, the fewest repeats, and each character to the simplest its
/// class holds, in strings' order.
public struct Matching: Domain, Refusing {
  /// The expression, as written.
  let pattern: String
  /// What it draws from: nothing, where it's refused.
  let root: PatternNode
  /// The expression read a scalar at a time, which every draw must match in full; nil where it's
  /// refused.
  let whole: Regex<AnyRegexOutput>?
  /// Why it has no strings; nil when it has some.
  let refusal: String?

  /// Strings `pattern` matches, refused for `refusal` or where it can't be drawn from.
  init(_ pattern: String, refusal: String? = nil) {
    self.pattern = pattern
    do throws(Unreadable) {
      let (compiled, read) = try Self.read(pattern, refused: refusal)
      whole = compiled
      root = read
      self.refusal = nil
    } catch {
      whole = nil
      root = .sequence([])
      self.refusal = error.message
    }
  }

  /// `pattern` compiled and read, or refused: for `refusal`, where there's one, or by `Regex`, or
  /// by the reader.
  private static func read(_ pattern: String, refused refusal: String?) throws(Unreadable) -> (
    Regex<AnyRegexOutput>, PatternNode
  ) {
    if let refusal {
      throw Unreadable(message: refusal)
    }
    return (try compiled(pattern), try PatternReader.read(pattern))
  }

  /// `pattern` as `Regex` compiles it, matching a scalar at a time, or refused with its reason.
  private static func compiled(_ pattern: String) throws(Unreadable) -> Regex<AnyRegexOutput> {
    do {
      return try Regex(pattern).matchingSemantics(.unicodeScalar)
    } catch {
      throw Unreadable(message: "proptastic: matching() needs a regular expression: \(error)")
    }
  }

  /// A string the expression matches, a Unicode scalar at a time.
  public func draw(_ source: Source) -> String {
    var drawn = String.UnicodeScalarView()
    root.draw(source, into: &drawn)
    return checked(String(drawn), by: source)
  }

  /// `drawn`, which the expression must match: one it doesn't is a bug in proptastic, and stops
  /// the run rather than check a value the property never asked for.
  func checked(_ drawn: String, by source: Source) -> String {
    if let whole, (try? whole.wholeMatch(in: drawn)) == nil {
      source.stop(
        because: "proptastic: matching() drew \(JSON.quoted(drawn)), which \(pattern) doesn't "
          + "match: a bug in proptastic.")
    }
    return drawn
  }
}
