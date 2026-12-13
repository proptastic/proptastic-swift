- **`decimals()` and `uuids()`.** `decimals()` draws Foundation's `Decimal` as its places, up to
  `.places(n)`'s most, then a 64-bit unscaled value, so a failure shrinks toward fewer places,
  then toward zero; about one try in five it's a tie, zero at the most places or the value's digits
  moved, as decision 158 lists. `uuids()` draws `UUID`s of version 4 and 7, their version and
  variant set by construction, and the nil and max UUIDs as edges.
