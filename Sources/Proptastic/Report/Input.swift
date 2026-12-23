/// A failing input as its failure writes it: each draw's value, its name where `.named(…)` gave
/// one (E8), and what `.writtenAs(…)` said as it was drawn again for the pin line.
struct Input {
  var values: [Any]
  /// Each draw's name, or nil, one for each value.
  var names: [String?]
  var notes: [Note] = []
  /// The version of the tz database its region zones' rules came from; nil when it drew none
  /// (decision 91).
  var tzdb: String?
  /// Each draw as the explain phase says it, where that isn't its value: `[_, _, 0]`, `a + 1`
  /// (decisions 192 and 193); nil, or none, for the rest. The pin line keeps every value.
  var general: [Spelled?] = []

  /// Each draw as the counterexample shows it, after its name where it has one: `amount = 100`;
  /// as the explain phase says it, where it does.
  var shown: [Spelled] {
    zip(values, names).enumerated().map { place, draw in
      let (value, name) = draw
      let form = (place < general.count ? general[place] : nil) ?? Proptastic.shown(value)
      return name.map { name in .field(prefix: name + " = ", value: form) } ?? form
    }
  }

  /// The pin line, `.example(…)`, its values as Swift source (E6), each of several draws' after a
  /// block comment naming it where it has a name, `.example(/* low */ 1, /* high */ 0)`, so a
  /// reader needn't count places (decision 31); nil when a value has no source form.
  var pin: Spelled? {
    guard let sources = Writer(notes: notes).all(values) else { return nil }
    let commented = zip(sources, names).map { source, name in
      guard let name, values.count > 1 else { return source }
      return Spelled.field(prefix: "/* \(name) */ ", value: source)
    }
    return .items(open: ".example(", items: commented, close: ")")
  }

  /// Each draw as an event lists it: its name, or null, and its value as the failure shows it
  /// but with every whole number in decimal, as it is, for a program to read (decision 188).
  var said: [JSON] {
    zip(values, names).map { value, name in
      let text = Proptastic.shown(value, raw: true).flat
      return .object([("name", .optional(name)), ("text", .string(text))])
    }
  }
}
