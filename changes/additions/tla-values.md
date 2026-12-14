- **TLA+ values, and `TLAValue`.** The values a stateful test gives a TLA+ spec for its state's
  variables are written through `Codable`, as a model's JSON writes them, without an enum's tag,
  and compared by the spec's own value: a set with an array holding the same members once each, in
  any order; a sequence with an array, in order; a function or a record with an object, by its
  keys' text; a number with a whole number; a string, or a model value, with a string. A step's
  arguments match a spec's `last` only of their own kind, so `"1"` is never `1`. A type of your own
  conforms to `TLAValue` to say its value itself, as TLC prints one.
