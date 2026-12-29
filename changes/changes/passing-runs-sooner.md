- **A passing property takes a fraction of the time.** In a debug build, as `swift test` makes, 100
  tries of a list of integers take 6 ms in place of 150, a filtered integer 4 ms in place of 137, a
  string 6 ms in place of 50 and an integer 3 ms in place of 11. A pass counted its draws' values
  one by one to see whether `.exhaustively()` could check them all; now the first few say when
  there are too many. A project's other properties no longer slow each one down: with 300, each
  read them all again, 160 ms. The same seed draws the same values.
