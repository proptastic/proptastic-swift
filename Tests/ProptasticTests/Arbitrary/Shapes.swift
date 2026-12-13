@testable import Proptastic

/// A line of an order, drawn by hand as `@Arbitrary` would draw it: each field by its key path.
struct Line: Equatable, Arbitrary {
  var quantity: UInt8
  var gift: Bool

  /// The total, a key path that isn't a field drawn.
  var double: Int { 2 * Int(quantity) }

  static func arbitrary(from source: Source, byType: ByType) -> Line {
    byType.record(Line.self) {
      Line(
        quantity: byType.field(\Line.quantity, from: source),
        gift: byType.field(\Line.gift, from: source))
    }
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(\Line.quantity)
    parts.holds(\Line.gift)
  }
}

/// An order of lines.
struct Ticket: Equatable, Arbitrary {
  var lines: [Line]

  static func arbitrary(from source: Source, byType: ByType) -> Ticket {
    byType.record(Ticket.self) { Ticket(lines: byType.field(\Ticket.lines, from: source)) }
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(\Ticket.lines)
  }
}

/// A sum that holds itself, drawn by hand as `@Arbitrary` would draw it.
indirect enum Sum: Equatable, Arbitrary {
  case number(UInt8)
  case plus(Sum, Sum)

  /// How many `plus` deep its first terms go.
  var depth: Int {
    guard case .plus(let left, _) = self else { return 0 }
    return 1 + left.depth
  }

  static func arbitrary(from source: Source, byType: ByType) -> Sum {
    byType.oneOf(
      Sum.self, from: source,
      [
        Variant(
          holds: { parts in parts.holds(UInt8.self) },
          draw: { source, byType in .number(byType.draw(UInt8.self, from: source)) }),
        Variant(
          holds: { parts in parts.holds(Sum.self) },
          draw: { source, byType in
            .plus(byType.draw(Sum.self, from: source), byType.draw(Sum.self, from: source))
          }),
      ])
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(UInt8.self)
    parts.holds(Sum.self)
  }
}

/// A tree whose only case holds itself, through a list that can be empty.
struct Tree: Equatable, Arbitrary {
  var children: [Tree]

  /// How many levels it has.
  var height: Int { 1 + (children.map(\.height).max() ?? 0) }

  static func arbitrary(from source: Source, byType: ByType) -> Tree {
    byType.oneOf(
      Tree.self, from: source,
      [
        Variant(
          holds: { parts in parts.holds([Tree].self) },
          draw: { source, byType in Tree(children: byType.draw([Tree].self, from: source)) })
      ])
  }

  static func holds(_ parts: inout Parts) {
    parts.holds([Tree].self)
  }
}

/// A type that holds nothing drawn by type.
struct Plain: Equatable, Arbitrary {
  static func arbitrary(from source: Source, byType: ByType) -> Plain {
    Plain()
  }
}
