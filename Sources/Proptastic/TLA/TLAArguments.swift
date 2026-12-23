extension TLA {
  /// A step's argument as a plain value, which a spec's `last` compares it with (decision 133): a
  /// whole number of any integer type, a string, an enum's case that holds no values by its name, a
  /// boolean, an array as a sequence, a `Set` as a set, a `Dictionary` as a function, by its keys'
  /// text, a `TLAValue` as it says, and any other value a model's JSON writes as a string, as a date,
  /// as that string. Nil for anything else, a struct or a floating-point number among them: no step
  /// of a spec is then this one.
  static func plain(_ argument: Any) -> TLA? {
    switch argument {
    case let truth as Bool: return .bool(truth)
    case let whole as any BinaryInteger: return .number(String(describing: whole))
    case let text as String: return .text(text)
    case let said as any TLAValue: return try? read(said.tla)
    case let map as any KeyedByText:
      let members = try? ModelJSON.$forTLA.withValue(true) { try map.members() }
      return members.map { members in TLA(.object(members)) }
    default: return reflected(argument)
    }
  }

  /// An argument `plain` didn't name the type of, by what it is: a collection or a set of plain
  /// values, an enum's case that holds none, or a value written as a string.
  private static func reflected(_ argument: Any) -> TLA? {
    let mirror = Mirror(reflecting: argument)
    let items = { mirror.children.map { child in plain(child.value) } }
    switch mirror.displayStyle {
    case .collection: return all(items()).map(TLA.seq)
    case .set: return all(items()).map(TLA.set)
    default:
      if let encodable = argument as? any Encodable {
        guard case .text(let text) = try? ModelJSON.written(encodable) else { return nil }
        return .text(text)
      }
      guard mirror.displayStyle == .enum, mirror.children.isEmpty else { return nil }
      return .text(String(describing: argument))
    }
  }

  /// Each of `values`, when none is nil.
  private static func all(_ values: [TLA?]) -> [TLA]? {
    let kept = values.compactMap { value in value }
    return kept.count == values.count ? kept : nil
  }

  /// Whether a step's argument, as `plain` gives it, is the spec's value `spec` in its `last`, each
  /// only of its own kind (decision 133): a number a whole number of the same digits, a string or a
  /// model value a string of the same text, a boolean a boolean, a sequence a list of the same items
  /// in order, a set a set of the same members, in any order, and a function or a record a map of the
  /// same keys, each its value. So `"1"` is never `1`, nor `"true"` `true`.
  static func isArgument(_ spec: TLA, _ argument: TLA) -> Bool {
    switch (spec, argument) {
    case (.seq(let items), .seq(let given)):
      items.count == given.count && zip(items, given).allSatisfy(isArgument)
    case (.set(let members), .set(let given)):
      covers(members, given, isArgument)
        && covers(given, members) { it, member in
          isArgument(member, it)
        }
    case (.map(let entries), .map(let given)):
      entries.count == given.count
        && zip(entries, given).allSatisfy { one, it in
          one.key == it.key && isArgument(one.value, it.value)
        }
    // TLC prints a function with nothing in it as it does an empty sequence, `<<>>`.
    case (.seq(let none), .map(let empty)): none.isEmpty && empty.isEmpty
    case (.number, .number), (.text, .text), (.bool, .bool): spec == argument
    default: false
    }
  }
}
