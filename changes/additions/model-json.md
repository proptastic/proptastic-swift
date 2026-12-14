- **A model's JSON, through `Codable`.** The values a property sends a model and the answer it
  checks are written by proptastic's own JSON over `Encodable`, the same as every edition writes
  them: every `FixedWidthInteger` up to `Int128` and `UInt128` an exact whole number, `Float` and
  `Double` floating point, a struct an object of its fields with a `nil` field `null`, an enum's
  case tagged with its name, `{"deposit": {"amount": 5}}`, or its name alone when it holds
  nothing. A `Set` is a set, so a model's array is compared with it in any order, and a
  `Dictionary` an object whatever its keys, a number's in decimal and an enum's by name.
