- **Strings, their alphabets and numerals.** `strings()` draws a `String` a Unicode scalar at a
  time in strings' order, `a` the simplest, leaning to the edge characters, formula triggers and
  whole grapheme clusters one character in four, with `ofLength`, `nonEmpty()`,
  `averageLength(_:)`, `from(…)`, `nonBlank()` and `singleLine()`. A length counts scalars, as
  `unicodeScalars` does, not `count`'s grapheme clusters (E17). The named alphabets are `String`'s
  static members, `strings().from(.letters, .digits)` (E27). `numerals()` draws text that looks
  like a number, for code that parses one.
