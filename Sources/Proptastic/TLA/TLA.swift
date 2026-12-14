/// A TLA+ value as TLC prints it, and a state's value as the code gives it, in one form both are
/// compared in (the `tlaValues` binding, E30): a number by its digits, a string or a model value as
/// its text, a boolean, a sequence, a set, and a function or a record as its keys' text and values,
/// sorted by key. The code's values are written through `Codable`, as a model's JSON writes them,
/// without a sum type's tag; they're compared by the spec's own value, so a TLA+ set is the same as
/// an array holding its members, each once, in any order.
indirect enum TLA: Equatable, Sendable {
  /// A whole number, its digits.
  case number(String)
  /// A string, or a model value, by its text.
  case text(String)
  case bool(Bool)
  /// A sequence, or an array the code gave.
  case seq([TLA])
  /// A set, in the order it was read.
  case set([TLA])
  /// A function or a record, each key as its text, sorted by it.
  case map([Entry])
  /// A value TLA+ has none of, as the code's JSON shows it: `null`, or a number with a fraction.
  case other(String)

  /// A function's or a record's key, as its text, and its value.
  struct Entry: Equatable, Sendable {
    let key: String
    let value: TLA

    init(_ key: String, _ value: TLA) {
      self.key = key
      self.value = value
    }
  }

  /// A function or a record, its keys sorted, the last of a key given twice kept.
  static func sorted(_ entries: [Entry]) -> TLA {
    let last = Dictionary(
      entries.map { entry in (entry.key, entry.value) }, uniquingKeysWith: { _, later in later })
    return .map(
      last.keys.sorted().compactMap { key in last[key].map { value in Entry(key, value) } })
  }

  /// The code's value, as a model's JSON wrote it.
  init(_ json: ModelJSON) {
    switch json {
    case .bool(let truth): self = .bool(truth)
    case .whole(let digits): self = .number(digits)
    case .text(let text): self = .text(text)
    case .array(let items): self = .seq(items.map(TLA.init))
    case .set(let members): self = .set(members.map(TLA.init))
    case .object(let members):
      self = .sorted(members.map { member in Entry(member.name, TLA(member.value)) })
    case .null, .float: self = .other(json.shown)
    }
  }

  /// `{A=approved, B=new}`, `[1, 2]`, `80`, `approved`: the value, for people.
  var plainly: String {
    switch self {
    case .number(let text), .text(let text), .other(let text): text
    case .bool(let truth): String(truth)
    case .seq(let items), .set(let items): "[" + items.map(\.plainly).joined(separator: ", ") + "]"
    case .map(let entries):
      "{" + entries.map { entry in "\(entry.key)=\(entry.value.plainly)" }.joined(separator: ", ")
        + "}"
    }
  }

  /// The value as a model's JSON writes it, which a value read from TLA+ text is given as.
  var json: ModelJSON {
    switch self {
    case .number(let digits): .whole(digits)
    case .text(let text), .other(let text): .text(text)
    case .bool(let truth): .bool(truth)
    case .seq(let items): .array(items.map(\.json))
    case .set(let members): .set(members.map(\.json))
    case .map(let entries):
      .object(entries.map { entry in ModelJSON.Member(entry.key, entry.value.json) })
    }
  }
}

/// A state: each variable by its name, its value.
typealias TLAState = [String: TLA]

extension TLA {
  /// Whether the code's value `code` is the spec's `spec`: a set the same members, each once, in
  /// any order; a sequence the same items in order; a function or a record the same keys, each its
  /// value; anything else the same value. A function and a sequence with nothing in them are the
  /// same, as TLA+ prints either as `<<>>`.
  static func allows(_ spec: TLA, _ code: TLA) -> Bool {
    switch (spec, code) {
    case (.set(let members), .seq(let items)), (.set(let members), .set(let items)):
      items.count == members.count && covers(members, items, allows)
        && covers(items, members) { item, member in allows(member, item) }
    case (.seq(let said), .seq(let items)):
      said.count == items.count && zip(said, items).allSatisfy(allows)
    case (.map(let said), .map(let entries)):
      said.count == entries.count
        && zip(said, entries).allSatisfy { one, it in
          one.key == it.key && allows(one.value, it.value)
        }
    case (.seq(let none), .map(let empty)), (.map(let empty), .seq(let none)):
      none.isEmpty && empty.isEmpty
    case (.other, _): false
    default: spec == code
    }
  }

  /// Whether each of `ones` is matched by some of `others`, as `matches` says.
  static func covers(_ ones: [TLA], _ others: [TLA], _ matches: (TLA, TLA) -> Bool) -> Bool {
    ones.allSatisfy { one in others.contains { other in matches(one, other) } }
  }

  /// Whether the code's `state` is the spec's state `spec`: each variable the code names has the
  /// spec's value, the spec's others left out.
  static func isState(_ spec: TLAState, _ state: TLAState) -> Bool {
    state.allSatisfy { name, value in
      spec[name].map { expected in allows(expected, value) } ?? false
    }
  }

  /// `position = 80, status = {A=approved, B=new}`: a state's variables, for people, by name.
  static func variables(_ state: TLAState) -> String {
    state.keys.sorted().compactMap { name in
      state[name].map { value in "\(name) = \(value.plainly)" }
    }
    .joined(separator: ", ")
  }
}
