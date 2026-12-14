- **`any(Character.self)` draws a `Character` by its type.** It's drawn as `strings()` draws each
  character, one choice in strings' order, `a` the simplest, leaning to an edge character one try
  in four, so `any([Character].self)` and an `@Arbitrary` type's `Character` field draw one too.
  There's no `characters()` word: each edition draws its own character type by type (E26).
