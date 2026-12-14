- **A law's near draw takes a neighbour of its own from strings, doubles and floats.** Where the
  hint asks, `strings()` swaps one letter's case by the contract's table of simple case pairs,
  Unicode 16.0.0, never the toolchain's own case data, and only to a letter the domain draws;
  `doubles()` and `floats()` take the next number either way or one 2^k away, k from -60 to 60,
  held to their bounds (decision 171). So `checkEquals()` finds an address equal ignoring case
  but hashed as written, and two doubles a hair apart that hash apart.
