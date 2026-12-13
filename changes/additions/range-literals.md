- **Ranges where a domain or a size goes.** `forAll(1...6, 0.0..<1.0)`, `lists(0..<10)` and
  `.ofSize(1...50)` take a range with its Swift meaning, for every standard integer type,
  `Double` and `Float`. A range is still a plain sequence, so `(1...6).map { … }` keeps its
  meaning in a test file that uses proptastic. A range that holds nothing, `3..<3`, fails its test
  as written, with the range to write in its place.
