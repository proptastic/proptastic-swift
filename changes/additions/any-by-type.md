- **`any(T.self)`, behind the `Arbitrary` protocol, and `.with` by key path.** Draw a value by its
  type: `any(UInt8.self)`, `any([Set<Int32>].self)`, `any(Trade.self)`. Every integer and
  floating-point type, `Bool`, `Optional`, `Array`, `Set` and `Dictionary` is drawn as its word
  draws it, and a type of your own conforms by drawing from the `Source`. Give one field a domain
  of its own wherever its type is drawn, however deep, by its key path:
  `any(Order.self).with(\Line.quantity, integers(UInt32.self).atLeast(1))`. A type that holds
  itself, through an enum's case, an `Optional` or a collection, draws only what ends it past 4
  levels deep, so every draw ends.
