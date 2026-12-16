import Foundation

/// `value` as a failure shows it to people (decision 30): a string quoted, with what a reader
/// can't see escaped (E7); a floating-point value's infinities `Infinity` and `-Infinity` and
/// not-a-number `NaN`, as every edition prints them (decision 117); bytes in hex, `[0xCA, 0xFE] as
/// [UInt8]` (decision 93); an array, set, dictionary, tuple, optional, struct or enum's payload
/// item by item, so a string inside one is shown the same way, a set's items and a dictionary's
/// entries in a stable order (E28); a `Date` as `java.time` writes an instant, to the nanosecond;
/// and anything else by its own `description`, with what can't
/// be seen escaped. Never `debugDescription`, whose escapes move with the toolchain.
func shown(_ value: Any) -> Spelled {
  let mirror = Mirror(reflecting: value)
  if mirror.displayStyle == .optional {
    return mirror.children.first.map {
      .items(open: "Optional(", items: [shown($0.value)], close: ")")
    }
      ?? .text("nil")
  }
  if let text = quoted(value) ?? special(value) ?? instant(value) { return .text(text) }
  if let bytes = byteString(value) { return hex(bytes) }
  if let form = gathered(mirror) { return form }
  if value is CustomStringConvertible || value is CustomDebugStringConvertible {
    return .text(Escaping.visible(String(describing: value)))
  }
  return built(value, mirror) ?? .text(Escaping.visible(String(describing: value)))
}

/// A string, substring or character as a Swift literal, `"a\u{202e}"`; nil for anything else.
func quoted(_ value: Any) -> String? {
  switch value {
  case let text as String: Escaping.quoted(text)
  case let text as Substring: Escaping.quoted(text)
  case let character as Character: Escaping.quoted(String(character))
  default: nil
  }
}

/// A floating-point value that isn't a number, or is infinite, as Java prints it: `NaN`,
/// `Infinity`, `-Infinity`; nil for anything else.
private func special(_ value: Any) -> String? {
  guard let real = value as? any FloatingPoint, !real.isFinite else { return nil }
  return real.isNaN ? "NaN" : real.sign == .minus ? "-Infinity" : "Infinity"
}

/// A `Date` as `java.time` writes an `Instant`, read in UTC to the nearest nanosecond, its
/// fraction in threes as it needs them, so two dates a millisecond apart never read the same:
/// `2001-01-01T00:00:00Z`, `2001-01-01T00:00:00.000000001Z`. A moment past the years `java.time`
/// holds is written as `Date` writes it. Nil for anything else.
func instant(_ value: Any) -> String? {
  guard let date = value as? Date else { return nil }
  guard let time = DateTime(nearest: date) else { return date.description }
  let seconds = time.nanos / nanosPerSecond
  let clock = [seconds / 3_600, seconds / 60 % 60, seconds % 60].map { part in padded(part, 2) }
  let fraction = fractionText(time.nanos % nanosPerSecond)
  return "\(time.day)T\(clock.joined(separator: ":"))\(fraction)Z"
}

/// A collection's items in brackets, as Swift writes it: `[1, 2]`, `Set([1, 2])`, `["a": 1]` (or
/// `[:]` empty), `(1, "a")` or `(low: 1, high: 2)`, a set's items and a dictionary's entries in
/// a stable order; nil for anything else.
private func gathered(_ mirror: Mirror) -> Spelled? {
  switch mirror.displayStyle {
  case .collection:
    return .items(open: "[", items: mirror.children.map { shown($0.value) }, close: "]")
  case .set: return .items(open: "Set([", items: inOrder(mirror).map { shown($0) }, close: "])")
  case .dictionary:
    let entries = inOrder(mirror).map { entry(Mirror(reflecting: $0)) }
    return entries.isEmpty ? .text("[:]") : .items(open: "[", items: entries, close: "]")
  case .tuple: return .items(open: "(", items: labelled(mirror), close: ")")
  default: return nil
  }
}

/// A dictionary's entry, its key and value, the two children of the pair its mirror holds:
/// `"a": 1`.
private func entry(_ pair: Mirror) -> Spelled {
  let parts = pair.children.map { shown($0.value) }
  return .field(prefix: parts[0].flat + ": ", value: parts[1])
}

/// Each of `mirror`'s children, after its label where it has one a person wrote: `held: 0`, but
/// `1` for a tuple's unlabelled `.0`.
private func labelled(_ mirror: Mirror) -> [Spelled] {
  mirror.children.map { child in
    guard let label = child.label, !label.hasPrefix(".") else { return shown(child.value) }
    return .field(prefix: label + ": ", value: shown(child.value))
  }
}

/// A struct with no `description` of its own as Swift prints one, `Order(held: 0, note: "a")`,
/// or an enum's case with its payload, `pay(amount: 5)`; nil for anything else.
private func built(_ value: Any, _ mirror: Mirror) -> Spelled? {
  switch mirror.displayStyle {
  case .struct:
    let name = String(describing: type(of: value))
    return .items(open: name + "(", items: labelled(mirror), close: ")")
  case .enum:
    guard let payload = mirror.children.first, let name = payload.label else { return nil }
    let inner = Mirror(reflecting: payload.value)
    let items = inner.displayStyle == .tuple ? labelled(inner) : [shown(payload.value)]
    return .items(open: name + "(", items: items, close: ")")
  default: return nil
  }
}
