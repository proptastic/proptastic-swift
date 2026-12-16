- **`any(String.self)` draws a `String` by its type.** It's drawn as `strings()` draws one, so an
  `@Arbitrary` struct with a `String` field, `@Arbitrary struct Trade { let symbol: String }`,
  compiles and draws it, and `.with(\Trade.symbol, symbols())` gives it a domain of its own, as
  Java's `any(String.class)` and Rust's `String` do.
