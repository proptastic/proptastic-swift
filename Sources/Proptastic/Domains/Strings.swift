/// Strings of any characters, `String`s, shortest first: `strings()`, `strings().ofLength(1...8)`,
/// `strings().from("ACGT")`. Each character past the least length is a choice of 1, then the
/// character's place in strings' order, and the string ends with a 0: `"é\n\"😀"` is
/// `1/1 233/1112063 1/1 105/1112063 1/1 64/1112063 1/1 126464/1112063 0/1`. The simplest
/// character is `a`; after the letters come digits, the rest of printable ASCII, the controls,
/// then the rest of Unicode, so a counterexample shrinks to the plainest characters that still
/// fail.
///
/// A string is drawn a Unicode scalar at a time, and a length counts them, as `unicodeScalars`
/// does, while `count` counts characters, each an extended grapheme cluster: `e` and a combining
/// accent are one, and so is a flag of two regional indicators (E17). A failure turns on
/// characters past printable ASCII last: a check that `count > 5` fails shrinks to `"aaaaaa"`
/// (decision 43).
///
/// At random, about one character in four is an edge character, where text handling breaks: the
/// characters escapes and separators use, whitespace beyond the space, the ends of ASCII and
/// Latin-1, characters past the Basic Multilingual Plane, combining marks and joiners, the bidi
/// controls, letters whose case mapping changes their length or script (`ß`, `İ`, `ı`, the Kelvin
/// sign), what regexes and templates read as syntax (`$`, `{`, `.`), digits other than ASCII's
/// (`٣`, `１`, `²`), characters that look like others or fold to them (`Ａ`, Cyrillic `а`), and
/// whole grapheme clusters, a family, a flag, a skin tone and a keycap, where the string has room.
/// A first character drawn as an edge is one time in 8 one a spreadsheet reads as a formula: `=`,
/// `+`, `-`, `@`, `＝`, a tab or a carriage return. Only the random draw leans to them, so a saved
/// counterexample draws as it always did.
///
/// ```swift
/// await forAll(strings()).check { text in
///   #expect(String(text.unicodeScalars) == text)
/// }
/// ```
public func strings() -> Strings {
  Strings(Strings.Spec(), refusal: nil)
}

/// Strings: made by `strings()`.
public struct Strings: Domain, Refusing, Equatable {
  /// What a string domain was asked for: its lengths and average length, its alphabet and its
  /// words.
  struct Spec: Equatable {
    var sizing = Sizing(words: .lengths)
    var alphabet: [Unicode.Scalar]?
    var nonBlank = false
    var singleLine = false
  }

  let spec: Spec
  /// The least length, at least 1 for a string that isn't blank.
  let least: Int
  /// The chance of one more character past the least: about 7 more, or what the average needs.
  let more: Double
  /// The characters drawn: the alphabet's, or every character, either without line breaks when
  /// asked.
  let letters: Letters
  /// The characters a blank string's mend draws from: the letters without whitespace.
  let solid: Letters
  /// Why the domain has no values, the first word that left it none; nil when it has some.
  let refusal: String?

  /// The domain `spec` asks for, refused for `refusal` or its lengths' refusal.
  init(_ spec: Spec, refusal: String?) {
    self.spec = spec
    let all = spec.alphabet.map(Letters.alphabet) ?? .all(.all)
    letters = spec.singleLine ? all.without(lineBreaks) : all
    solid = letters.without(whitespaceScalars)
    least = max(spec.sizing.least, spec.nonBlank ? 1 : 0)
    var drawing = spec.sizing
    drawing.least = least
    more = drawing.more
    self.refusal = refusal ?? spec.sizing.refusal
  }

  /// In a string's span, its least length, then one more character for each flag that comes up,
  /// to its most, each in an element's span from its flag where it has one; then, where it's
  /// blank and mustn't be, one place drawn again; then, where a law's near draw hints, one
  /// letter's case swapped.
  public func draw(_ source: Source) -> String {
    let string = source.open(.string)
    defer { source.close(string) }
    let itself = source.measured.sizing()
    let text = scalars(source)
    source.measured.sized(itself, .string, text.count)
    var drawn = String.UnicodeScalarView()
    drawn.append(contentsOf: text)
    return String(drawn)
  }

  /// The string's characters, as `draw` says.
  private func scalars(_ source: Source) -> [Unicode.Scalar] {
    var text: [Unicode.Scalar] = []
    var blank = true
    while true {
      let flag = source.mark
      guard text.count < least || (text.count < spec.sizing.most && source.flag(more)) else {
        break
      }
      let scalar = character(source, from: flag, at: text.count)
      blank = blank && whitespaceScalars.contains(scalar)
      text.append(scalar)
    }
    if spec.nonBlank && blank {
      text[Int(source.choice(UInt64(text.count - 1)))] = solid.draw(source)
    }
    if let hint = source.hint, let swapped = caseSwapped(text, hint) {
      source.tookHint()
      text = swapped
    }
    return text
  }

  /// `text` with one letter's case swapped, where a law's near draw hints (decision 171): of its
  /// letters in the contract's table whose other case this domain draws, counted from the start,
  /// the one at `hint` mod their count. Nil where there's no such letter.
  func caseSwapped(_ text: [Unicode.Scalar], _ hint: UInt64) -> [Unicode.Scalar]? {
    let swaps = text.indices.compactMap { at in
      otherCase(text[at]).flatMap { other in letters.holds(other) ? (at, other) : nil }
    }
    guard !swaps.isEmpty else { return nil }
    let (at, other) = swaps[Int(hint % UInt64(swaps.count))]
    var swapped = text
    swapped[at] = other
    return swapped
  }

  /// The character at `at` in a string, in an element's span from `flag`: from every character,
  /// after its lean to the edges, the triggers and the clusters; from an alphabet, as it draws.
  private func character(_ source: Source, from flag: Int, at: Int) -> Unicode.Scalar {
    guard case .all(let all) = letters else {
      let element = source.open(.element, from: flag)
      defer { source.close(element) }
      return letters.draw(source)
    }
    all.lean(source, first: at == 0, room: spec.sizing.most - at) { after in
      at + after >= least
    }
    let element = source.open(.element, from: flag)
    defer { source.close(element) }
    return all.plain(source)
  }

  /// Strings of the alphabets' characters only: `strings().from("ACGT")`, or several, one after
  /// another, `strings().from(.letters, .digits)`, with proptastic's alphabets, `String`'s static
  /// members. Each character, a Unicode scalar, is drawn as often as another, so one given twice
  /// is drawn twice as often, and the first is the simplest, the character a counterexample
  /// shrinks to. An alphabet turns off the awkward characters `strings()` leans to, so keep
  /// `strings()` where untrusted text comes in.
  ///
  /// ```swift
  /// await forAll(strings().from("ACGT")).check { strand in
  ///   #expect(strand.allSatisfy { base in "ACGT".contains(base) })
  /// }
  /// ```
  public func from(_ alphabets: String...) -> Strings {
    let alphabet = alphabets.flatMap(\.unicodeScalars)
    guard !alphabet.isEmpty else {
      return Strings(spec, refusal: refusal ?? "proptastic: from() needs at least one character.")
    }
    return respecified { spec in spec.alphabet = alphabet }
  }

  /// At least one character that isn't whitespace, built so, never filtered: a string drawn all
  /// whitespace has one of its characters, at a drawn place, drawn again from those that aren't,
  /// so no try is discarded and a counterexample shrinks to `"a"`. Whitespace is Unicode's
  /// White_Space and the separators below the space, U+001C to U+001F, each a Unicode scalar
  /// (decision 96).
  ///
  /// ```swift
  /// await forAll(strings().nonBlank()).check { name in
  ///   #expect(!name.unicodeScalars.allSatisfy { scalar in scalar.properties.isWhitespace })
  /// }
  /// ```
  public func nonBlank() -> Strings {
    respecified { spec in spec.nonBlank = true }
  }

  /// No line breaks: line feed, carriage return, the vertical tab, form feed, next line, and the
  /// line and paragraph separators are never drawn, left out by their place rather than filtered
  /// (decision 96). Other awkward characters stay.
  ///
  /// ```swift
  /// await forAll(strings().singleLine()).check { line in
  ///   #expect(line.split(whereSeparator: \.isNewline).count <= 1)
  /// }
  /// ```
  public func singleLine() -> Strings {
    respecified { spec in spec.singleLine = true }
  }

  /// About `average` characters on average, within the bounds: `strings().averageLength(30)`.
  /// Without it, a string is its least length and about 7 more. The longest bound still cuts a
  /// draw off, so an average near it comes out a little shorter.
  ///
  /// ```swift
  /// await forAll(strings().averageLength(40)).check { text in
  ///   #expect(text.split(separator: " ").joined(separator: " ").count <= text.count)
  /// }
  /// ```
  public func averageLength(_ average: Double) -> Strings {
    respecified { spec in spec.sizing = spec.sizing.averaging(average) }
  }

  /// At least one character.
  public func nonEmpty() -> Strings {
    respecified { spec in spec.sizing = spec.sizing.nonEmpty() }
  }

  /// This domain as `change` asks, or as it was, refused, where the change leaves nothing to draw.
  func respecified(_ change: (inout Spec) -> Void) -> Strings {
    var changed = spec
    change(&changed)
    let domain = Strings(changed, refusal: refusal)
    guard let none = domain.nothingToDraw else { return domain }
    return Strings(spec, refusal: refusal ?? none)
  }

  /// Why this domain has no character to draw: a string that isn't blank with no room for a
  /// character or none but whitespace to draw, or a single line of an alphabet of line breaks.
  private var nothingToDraw: String? {
    if spec.nonBlank && spec.sizing.most < 1 {
      return "proptastic: nonBlank() needs room for a character: a longest length of 1 or more."
    }
    if spec.nonBlank && solid.isEmpty {
      return "proptastic: nonBlank() needs a character that isn't whitespace in the alphabet."
    }
    if letters.isEmpty {
      return "proptastic: singleLine() leaves no characters: the alphabet is only line breaks."
    }
    return nil
  }
}
