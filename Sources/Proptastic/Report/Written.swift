import Foundation

/// A value `.writtenAs(…)` said how to write, noted as it was drawn for a pin line: its type, how
/// it's shown, and its source, nil when the form threw.
struct Note {
  let kind: ObjectIdentifier
  let shown: String
  let source: String?
}

/// How a pin line writes a value as the Swift source that builds it (decision 30, the `literals`
/// binding, E6): `50 as Int64`, `Int64.min`, `Double.nan`, `1.5 as Float`, `"alice"`, `[1, 2]`,
/// `Set([1, 2])`, `["a": 1]`, `Optional(5)`, `nil`, `(low: 1, high: 2)`, `Order(held: 0)` with
/// its argument labels, `.buy`, `.card("x")`, and a byte string in hex, `[0xCA, 0xFE] as [UInt8]`
/// (decision 93). A value `.writtenAs(…)` noted is written as its form says (decision 95), found
/// by its type and how it's shown, the two things it carries wherever it ends up.
///
/// A value with no source form, a class's, or a struct or an enum that reflects itself otherwise
/// than by its fields, makes what holds it have none.
struct Writer {
  /// What `.writtenAs(…)` said, as the input was drawn again for its pin line, by type.
  let notes: [ObjectIdentifier: [Note]]

  /// A writer of values `notes` says how to write, and the rest as their types are written.
  init(notes: [Note] = []) {
    self.notes = Dictionary(grouping: notes, by: \.kind)
  }

  /// `value` as Swift source; nil when it has none.
  func source(_ value: Any) -> Spelled? {
    if let note = noted(value) { return note.source.map(Spelled.text) }
    if let writes = value as? any WritesItself { return writes.written }
    let mirror = Mirror(reflecting: value)
    // An optional first: casting one to a type it may hold casts what it holds.
    if mirror.displayStyle == .optional { return optional(mirror) }
    if let text = literal(value) ?? foundation(value) { return .text(text) }
    if let bytes = byteString(value) { return hex(bytes) }
    return reflected(value, mirror)
  }

  /// `Optional(5)`, or `nil`; `.some(nil)` for an optional holding an optional, as
  /// `Optional(nil)` builds `nil` there, not the value that failed.
  private func optional(_ mirror: Mirror) -> Spelled? {
    guard let some = mirror.children.first else { return .text("nil") }
    let nested = Mirror(reflecting: some.value).displayStyle == .optional
    let open = nested ? ".some(" : "Optional("
    return source(some.value).map { inner in .items(open: open, items: [inner], close: ")") }
  }

  /// `value` as source by what `mirror` shows of it: a collection, a tuple, a struct
  /// or an enum, built from its parts; nil for anything else.
  private func reflected(_ value: Any, _ mirror: Mirror) -> Spelled? {
    switch mirror.displayStyle {
    case .collection: return all(mirror.children.map(\.value)).map { items in bracketed(items) }
    case .set: return all(inOrder(mirror)).map { items in bracketed(items, as: "Set(") }
    case .dictionary: return dictionary(mirror)
    case .tuple: return fields(mirror).map { items in .items(open: "(", items: items, close: ")") }
    case .struct where !(value is CustomReflectable): return structure(value, mirror)
    case .enum where !(value is CustomReflectable): return enumCase(value, mirror)
    default: return nil
    }
  }

  /// Each of `values` as source; nil when one has none.
  func all(_ values: [Any]) -> [Spelled]? {
    let sources = values.compactMap(source)
    return sources.count == values.count ? sources : nil
  }

  /// The note for `value`, the first of its type shown as it is; nil when there's none.
  private func noted(_ value: Any) -> Note? {
    guard let ofKind = notes[ObjectIdentifier(type(of: value))] else { return nil }
    let text = shown(value).flat
    return ofKind.first { note in note.shown == text }
  }

  /// A dictionary's entries in a stable order, `["a": 1]`, or `[:]`.
  private func dictionary(_ mirror: Mirror) -> Spelled? {
    var entries: [Spelled] = []
    for pair in inOrder(mirror).map({ pair in Mirror(reflecting: pair).children.map(\.value) }) {
      guard let key = source(pair[0]), let value = source(pair[1]) else { return nil }
      entries.append(.field(prefix: key.flat + ": ", value: value))
    }
    return entries.isEmpty ? .text("[:]") : bracketed(entries)
  }

  /// Each of `mirror`'s children as source, after its label where it has one a person wrote:
  /// `held: 0`, but `1` for a tuple's unlabelled `.0`; nil when one has no source.
  private func fields(_ mirror: Mirror) -> [Spelled]? {
    let fields = mirror.children.compactMap { child -> Spelled? in
      guard let value = source(child.value) else { return nil }
      guard let label = child.label, !label.hasPrefix(".") else { return value }
      return .field(prefix: label + ": ", value: value)
    }
    return fields.count == mirror.children.count ? fields : nil
  }

  /// A struct built by its memberwise initializer, `Order(held: 0, note: "a")`.
  private func structure(_ value: Any, _ mirror: Mirror) -> Spelled? {
    fields(mirror).map { items in .items(open: typeName(value) + "(", items: items, close: ")") }
  }

  /// An enum's case, `.buy`, or with its payload, `.card("x")`, `.split(first: 1, second: "b")`;
  /// nil for a case with no payload whose type describes itself, as its name can't be read then.
  private func enumCase(_ value: Any, _ mirror: Mirror) -> Spelled? {
    guard let payload = mirror.children.first, let name = payload.label else {
      let describes = value is CustomStringConvertible || value is CustomDebugStringConvertible
      return describes ? nil : .text("." + String(describing: value))
    }
    let inner = Mirror(reflecting: payload.value)
    let items =
      inner.displayStyle == .tuple ? fields(inner) : source(payload.value).map { value in [value] }
    return items.map { items in .items(open: "." + name + "(", items: items, close: ")") }
  }
}

/// `items` in brackets, `[1, 2]`, after `name` where one's given: `Set([1, 2])`.
private func bracketed(_ items: [Spelled], as name: String = "") -> Spelled {
  .items(open: name + "[", items: items, close: name.isEmpty ? "]" : "])")
}

/// A string, character, boolean or number as a literal: a whole number at or near its type's bound
/// by its name, `Int64.min`, one near a power of two in hex, `0xFFFF_FFFF as UInt64` (decision
/// 188), any other of a type but `Int` with its type, `50 as Int64`; a floating-point type's
/// not-a-number and infinities by their names, `Double.nan`, and a value of a type but `Double`
/// with its type, `1.5 as Float`, or read from its text when it's subnormal, `Float("1e-45")!`. Nil
/// for anything else.
private func literal(_ value: Any) -> String? {
  if let text = quoted(value) { return text }
  return switch value {
  case let truth as Bool: String(truth)
  case let whole as any FixedWidthInteger: WholeNumbers.source(whole)
  case let real as any BinaryFloatingPoint: floatingPoint(real)
  default: nil
  }
}

/// `value` as a literal of its type: `Double.nan`, `-Float.infinity`, `1.5 as Float`, or `1.5`
/// for a `Double`. A subnormal is read from its text, `Double("5e-324")!`, as swiftc warns that its
/// literal underflows, and a pin must build where warnings are errors: a `Float`'s everywhere, and
/// a `Double`'s on Intel, where literals are read as `Float80` first.
private func floatingPoint<Real: BinaryFloatingPoint>(_ value: Real) -> String {
  let name = String(describing: Real.self)
  if value.isNaN { return name + ".nan" }
  if value.isInfinite { return (value.sign == .minus ? "-" : "") + name + ".infinity" }
  let digits = String(describing: value)
  if value.isSubnormal { return "\(name)(\"\(digits)\")!" }
  return Real.self == Double.self ? digits : "\(digits) as \(name)"
}

/// Foundation's values proptastic draws, built exactly: a `Date` from its interval, a `UUID` and a
/// `Decimal` from their text, a `Duration` from its components. Nil for anything else.
private func foundation(_ value: Any) -> String? {
  switch value {
  case let date as Date:
    "Date(timeIntervalSinceReferenceDate: \(date.timeIntervalSinceReferenceDate))"
  case let uuid as UUID: "UUID(uuidString: \"\(uuid.uuidString)\")!"
  case let decimal as Decimal: "Decimal(string: \"\(decimal)\")!"
  case let duration as Duration:
    "Duration(secondsComponent: \(duration.components.seconds), "
      + "attosecondsComponent: \(duration.components.attoseconds))"
  default: nil
  }
}

/// `value` as bytes, where it's a `[UInt8]`: never an empty array of another type, which casts to
/// one.
func byteString(_ value: Any) -> [UInt8]? {
  type(of: value) == [UInt8].self ? value as? [UInt8] : nil
}

/// Bytes as Swift writes them in hex, upper-case digits, cast so they aren't read as `[Int]`:
/// `[0xCA, 0xFE] as [UInt8]` (decision 93), on the counterexample line and the pin line alike.
func hex(_ bytes: [UInt8]) -> Spelled {
  let items = bytes.map { byte in Spelled.text(String(format: "0x%02X", byte)) }
  return .items(open: "[", items: items, close: "] as [UInt8]")
}

/// A type's name as the test's code names it: from its module, `Outer.Side`, or, for a type
/// declared in a function or kept to its file, which has no name from its module, its own, `Side`.
func typeName(_ value: Any) -> String {
  let reflected = String(reflecting: type(of: value))
  if reflected.contains(" ") { return String(describing: type(of: value)) }
  return String(reflected.drop { character in character != "." }.dropFirst())
}

/// A set's items, or a dictionary's entries, in a stable order (E28): by how each item, or each
/// entry's key, is shown with its whole numbers in decimal, runs of digits by their value, as
/// Rust's are, since a `Set` and a `Dictionary` iterate in an order that changes from one process
/// to the next. Decimal, so `UInt64.max` comes after `5` and `0x1_0000_0000` (decision 188).
func inOrder(_ mirror: Mirror) -> [Any] {
  let entries = mirror.displayStyle == .dictionary
  let keyed = mirror.children.map { child in
    let key = entries ? Mirror(reflecting: child.value).children.map(\.value)[0] : child.value
    return (key: shown(key, raw: true).flat, value: child.value)
  }
  return keyed.sorted { first, second in naturallyBefore(first.key, second.key) }.map(\.value)
}

/// Whether `first` comes before `second` as a person orders them: runs of digits by their value,
/// leading zeros aside, so `2` before `10`, and the rest a code point at a time.
func naturallyBefore(_ first: String, _ second: String) -> Bool {
  var left = Substring(first).unicodeScalars
  var right = Substring(second).unicodeScalars
  while let one = left.first, let other = right.first {
    let digits = isDigit(one) && isDigit(other)
    let ones = digits ? left.prefix(while: isDigit) : left.prefix(1)
    let others = digits ? right.prefix(while: isDigit) : right.prefix(1)
    let (oneKey, otherKey) = (orderKey(ones, digits: digits), orderKey(others, digits: digits))
    if oneKey.lexicographicallyPrecedes(otherKey) { return true }
    if otherKey.lexicographicallyPrecedes(oneKey) { return false }
    left = left.dropFirst(ones.count)
    right = right.dropFirst(others.count)
  }
  return left.count < right.count
}

/// Whether `scalar` is an ASCII digit.
private func isDigit(_ scalar: Unicode.Scalar) -> Bool {
  ("0"..."9").contains(scalar)
}

/// How a piece of text orders: a run of `digits` by its value, its length without leading zeros
/// and then its digits; a character by its code point.
private func orderKey(_ piece: Substring.UnicodeScalarView, digits: Bool) -> [UInt32] {
  guard digits else { return piece.map(\.value) }
  let significant = piece.drop { scalar in scalar == "0" }
  return [UInt32(significant.count)] + significant.map(\.value)
}
