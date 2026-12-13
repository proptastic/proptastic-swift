- **Strings a regex matches.** `strings().matching(#"[A-Z]{3}-\d{4}"#)` draws strings a regular
  expression in Swift's `Regex` syntax matches in full, read by proptastic's own parser and each
  draw checked with `wholeMatch` a Unicode scalar at a time (E16). Each alternative is as likely as
  another, a repeat is its least and about 7 more, and a character is the simplest its class holds
  first, so a counterexample shrinks to `"AAA-0000"`. A part that draws no character, a
  lookaround, a back reference, a boundary, a flag or a Unicode property, is refused by name.
