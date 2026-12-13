- **`integers()` of every width, and `booleans()`.** `integers()` draws an `Int`, and
  `integers(UInt8.self)` any standard integer type up to `Int128` and `UInt128`, bounded by
  `.atLeast`, `.atMost`, `.greaterThan` and `.lessThan`, with `.excluding(0)` stepping over the
  values it leaves out. A choice of 0 is 0 or the bound nearest it; at random both ends come up
  often, and so do the widths where narrowing and overflow break, 127 and 128 on up. A domain
  with no values, `integers().atLeast(10).atMost(1)`, fails its test saying why and how to fix it.
