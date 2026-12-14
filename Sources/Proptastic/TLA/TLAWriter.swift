extension TLA {
  /// The value written back as TLA+, for TLC to read: a number as its digits, a string quoted, but
  /// a model value of `models`, those the config declares, bare; a set `{…}`, a sequence `<<…>>`,
  /// and a function `(A :> "new" @@ B :> "new")`, a key of digits as a number. Refused for a value
  /// TLA+ has none of.
  func written(models: [String]) throws(NotTLA) -> String {
    switch self {
    case .bool(let truth): return truth ? "TRUE" : "FALSE"
    case .number(let digits): return digits
    case .text(let text): return models.contains(text) ? text : Self.quoted(text)
    case .set(let members): return "{" + (try Self.all(members, models)) + "}"
    case .seq(let items): return "<<" + (try Self.all(items, models)) + ">>"
    case .map(let entries) where entries.isEmpty: return "[key \\in {} |-> 0]"
    case .map(let entries):
      var written: [String] = []
      for entry in entries {
        written.append(
          Self.key(entry.key, models) + " :> " + (try entry.value.written(models: models)))
      }
      return "(" + written.joined(separator: " @@ ") + ")"
    case .other(let text): throw NotTLA(reason: "TLA+ has no value \(text)")
    }
  }

  /// `values` written back, separated by commas.
  private static func all(_ values: [TLA], _ models: [String]) throws(NotTLA) -> String {
    var written: [String] = []
    for value in values { written.append(try value.written(models: models)) }
    return written.joined(separator: ", ")
  }

  /// A function's key written back: digits as a number, a model value bare, anything else as text.
  private static func key(_ key: String, _ models: [String]) -> String {
    whole(key) || models.contains(key) ? key : quoted(key)
  }

  /// `"text"`, its backslashes and quotes escaped as TLA+ reads them.
  static func quoted(_ text: String) -> String {
    "\"" + text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"") + "\""
  }
}
