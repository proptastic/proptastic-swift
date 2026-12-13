/// A value written out, as a failure shows it to people or, for a pin line, as Swift source: a
/// literal, `50`; brackets around items, `[1, 2]`, `Optional(5)`, `Order(held: 0)`; or a field,
/// `held: 0`.
///
/// Flat when it fits its line. Too wide, it breaks as `swift format` breaks a call: each item on a
/// line of its own, four spaces further in, a comma after each, and the closing bracket on a line
/// of its own; brackets around one item that is itself in brackets stay on the line, as
/// `Optional([` does. A literal never breaks. It is the same source either way, as Swift takes a
/// comma after a call's last argument, so a pin line broken over lines still compiles.
indirect enum Spelled: Equatable, Sendable {
  /// A literal, written as it is: `50`, `"alice"`, `Side.buy`.
  case text(String)
  /// `open`, the items, `close`: `[` and `]`, `Optional(` and `)`.
  case items(open: String, items: [Spelled], close: String)
  /// `prefix` then `value`: a field, `held: 0`, or a dictionary's entry, `"a": 1`.
  case field(prefix: String, value: Spelled)

  /// On one line, however long.
  var flat: String {
    switch self {
    case .text(let text): text
    case .items(let open, let items, let close):
      open + items.map(\.flat).joined(separator: ", ") + close
    case .field(let prefix, let value): prefix + value.flat
    }
  }

  /// Written from `column` of a line indented `indent`: flat if it fits in `width`, else broken
  /// as `swift format` breaks it.
  func rendered(from column: Int, indent: Int, width: Int) -> String {
    let flat = flat
    if column + flat.unicodeScalars.count <= width { return flat }
    switch self {
    case .text: return flat
    case .field(let prefix, let value):
      let after = column + prefix.unicodeScalars.count
      return prefix + value.rendered(from: after, indent: indent, width: width)
    case .items(let open, let items, let close):
      guard let only = items.first, items.count == 1 else {
        return items.isEmpty ? flat : broken((open, close), items, indent: indent, width: width)
      }
      switch only {
      case .text: return flat
      case .field: return broken((open, close), items, indent: indent, width: width)
      case .items:
        let after = column + open.unicodeScalars.count
        return open + only.rendered(from: after, indent: indent, width: width) + close
      }
    }
  }
}

/// `open`, each item on a line of its own four spaces in from `indent` with a comma after it, then
/// `close` on a line of its own.
private func broken(
  _ ends: (open: String, close: String), _ items: [Spelled], indent: Int, width: Int
) -> String {
  let inner = indent + 4
  let pad = String(repeating: " ", count: inner)
  let lines = items.map { item in
    "\n" + pad + item.rendered(from: inner, indent: inner, width: width) + ","
  }
  return ends.open + lines.joined() + "\n" + String(repeating: " ", count: indent) + ends.close
}
