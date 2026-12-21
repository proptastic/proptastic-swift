import Foundation

/// `value` as a failure shows it to people (decision 30): a string quoted, with what a reader
/// can't see escaped (E7); a floating-point value's infinities `Infinity` and `-Infinity`,
/// not-a-number `NaN` and a finite `Double` or `Float`, `1.0E-5`, as Java prints them, in every
/// edition (decisions 117 and 195); bytes in hex, `[0xCA, 0xFE] as
/// [UInt8]` (decision 93); an array, set, dictionary, tuple, optional, struct or enum's payload
/// item by item, so a string inside one is shown the same way, a set's items and a dictionary's
/// entries in a stable order (E28); a `Date` as `java.time` writes an instant, to the nanosecond;
/// a whole number at or near its type's bound by its name, `UInt64.max`, and one near a power of
/// two in hex, `0xFFFF_FFFF` (decision 188), or, `raw`, every whole number in decimal, as it is,
/// for what a program reads; and anything else by its own `description`, with what can't be seen
/// escaped. Never `debugDescription`, whose escapes move with the toolchain.
func shown(_ value: Any, raw: Bool = false) -> Spelled {
  let mirror = Mirror(reflecting: value)
  if mirror.displayStyle == .optional {
    return mirror.children.first.map {
      .items(open: "Optional(", items: [shown($0.value, raw: raw)], close: ")")
    }
      ?? .text("nil")
  }
  if let text = quoted(value) ?? special(value) ?? instant(value) { return .text(text) }
  if let bytes = byteString(value) { return hex(bytes) }
  if let whole = value as? any FixedWidthInteger, !raw { return .text(WholeNumbers.shown(whole)) }
  if let form = gathered(mirror, raw) { return form }
  if value is CustomStringConvertible || value is CustomDebugStringConvertible {
    return .text(Escaping.visible(String(describing: value)))
  }
  return built(value, mirror, raw) ?? .text(Escaping.visible(String(describing: value)))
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

/// A floating-point value as Java prints it (decisions 117 and 195): not-a-number and the
/// infinities `NaN`, `Infinity` and `-Infinity`, and a finite `Double` or `Float` as
/// ``JavaDecimal`` writes it, `1.0E-5`; nil for anything else.
private func special(_ value: Any) -> String? {
  guard let real = value as? any FloatingPoint else { return nil }
  if real.isNaN { return "NaN" }
  if real.isInfinite { return real.sign == .minus ? "-Infinity" : "Infinity" }
  return switch value {
  case let double as Double: JavaDecimal.text(double)
  case let float as Float: JavaDecimal.text(float)
  default: nil
  }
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
private func gathered(_ mirror: Mirror, _ raw: Bool) -> Spelled? {
  switch mirror.displayStyle {
  case .collection:
    return .items(open: "[", items: mirror.children.map { shown($0.value, raw: raw) }, close: "]")
  case .set:
    return .items(open: "Set([", items: inOrder(mirror).map { shown($0, raw: raw) }, close: "])")
  case .dictionary:
    let entries = inOrder(mirror).map { entry(Mirror(reflecting: $0), raw) }
    return entries.isEmpty ? .text("[:]") : .items(open: "[", items: entries, close: "]")
  case .tuple: return .items(open: "(", items: labelled(mirror, raw), close: ")")
  default: return nil
  }
}

/// A dictionary's entry, its key and value, the two children of the pair its mirror holds:
/// `"a": 1`.
private func entry(_ pair: Mirror, _ raw: Bool) -> Spelled {
  let parts = pair.children.map { shown($0.value, raw: raw) }
  return .field(prefix: parts[0].flat + ": ", value: parts[1])
}

/// Each of `mirror`'s children, after its label where it has one a person wrote: `held: 0`, but
/// `1` for a tuple's unlabelled `.0`.
private func labelled(_ mirror: Mirror, _ raw: Bool) -> [Spelled] {
  mirror.children.map { child in
    let value = shown(child.value, raw: raw)
    guard let label = child.label, !label.hasPrefix(".") else { return value }
    return .field(prefix: label + ": ", value: value)
  }
}

/// A struct with no `description` of its own as Swift prints one, `Order(held: 0, note: "a")`,
/// or an enum's case with its payload, `pay(amount: 5)`; nil for anything else.
private func built(_ value: Any, _ mirror: Mirror, _ raw: Bool) -> Spelled? {
  switch mirror.displayStyle {
  case .struct:
    let name = String(describing: type(of: value))
    return .items(open: name + "(", items: labelled(mirror, raw), close: ")")
  case .enum:
    guard let payload = mirror.children.first, let name = payload.label else { return nil }
    let inner = Mirror(reflecting: payload.value)
    let items =
      inner.displayStyle == .tuple ? labelled(inner, raw) : [shown(payload.value, raw: raw)]
    return .items(open: name + "(", items: items, close: ")")
  default: return nil
  }
}
