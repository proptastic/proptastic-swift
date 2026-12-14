- **`.exhaustively()` runs every value of small draws, once each.** In place of random tries,
  after any corpus entries, each value runs simplest first, found by counting through the choices
  that draw it (decision 47); a pass says `passed every value, all <n>`. Draws with more than
  100,000 values are refused, naming the most. A random pass whose draws have no more values than
  it tried says how to check them all.
