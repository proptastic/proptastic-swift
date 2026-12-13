- **`bytes()`, `.edges(…)` and `.excluding(…)` on every domain.** `bytes()` draws `[UInt8]`, and
  one try in 8 an edge: empty, all zero, all 0xFF, or the invalid UTF-8 a decoder must refuse.
  `.edges(1900, 2000, 2100)` adds edge values of your own, drawn one try in 8. `.excluding(…)`
  leaves values out of any domain: whole numbers and `elements` step over them, so none is drawn;
  any other domain rejects one as a filter does.
