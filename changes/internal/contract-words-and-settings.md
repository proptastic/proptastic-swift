- **The contract tests hold every word and setting.** Swift's adoption counted the contract's
  differences and scenarios, so a word or setting Swift lacked went unseen.
  `VocabularyContractTests` now fails on a word the sources declare nowhere public, or a setting
  `Setting` doesn't read, unless a difference the contract registers for Swift lists it, and on a
  word an absent one lists that Swift has. The contract is pinned where it registers the gaps
  1.2.0 leaves (S19 to S23).
