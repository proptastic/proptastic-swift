import Testing

@testable import Proptastic

/// A type whose values hold others of its ring.
private protocol Row: Arbitrary {
  /// How many values are one inside the next, at most, this one counted.
  var row: Int { get }
}

extension Optional where Wrapped: Row {
  fileprivate var row: Int { self?.row ?? 0 }
}

/// A record that holds up to one of `Held`: a class, as a Swift struct can't hold itself.
private protocol Single: Row {
  associatedtype Held: Row
  init(next: Held?)
  var next: Held? { get }
}

extension Single {
  var row: Int { 1 + next.row }

  static func arbitrary(from source: Source, byType: ByType) -> Self {
    byType.record(Self.self) { Self(next: byType.draw(Held?.self, from: source)) }
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(Held?.self)
  }
}

private final class Branch: Row {
  let value: Int
  let left: Branch?
  let right: Branch?

  init(value: Int, left: Branch?, right: Branch?) {
    self.value = value
    self.left = left
    self.right = right
  }

  var row: Int { 1 + max(left.row, right.row) }

  static func arbitrary(from source: Source, byType: ByType) -> Branch {
    byType.record(Branch.self) {
      Branch(
        value: byType.draw(Int.self, from: source),
        left: byType.draw(Branch?.self, from: source),
        right: byType.draw(Branch?.self, from: source))
    }
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(Int.self)
    parts.holds(Branch?.self)
  }
}

private indirect enum Term: Row {
  case number(Int)
  case negated(Term)
  case sum(Term, Term)

  var row: Int {
    switch self {
    case .number: 1
    case .negated(let inner): 1 + inner.row
    case .sum(let left, let right): 1 + max(left.row, right.row)
    }
  }

  static func arbitrary(from source: Source, byType: ByType) -> Term {
    byType.oneOf(
      Term.self, from: source,
      [
        Variant(
          holds: { parts in parts.holds(Int.self) },
          draw: { source, byType in .number(byType.draw(Int.self, from: source)) }),
        Variant(
          holds: { parts in parts.holds(Term.self) },
          draw: { source, byType in .negated(byType.draw(Term.self, from: source)) }),
        Variant(
          holds: { parts in parts.holds(Term.self) },
          draw: { source, byType in
            .sum(byType.draw(Term.self, from: source), byType.draw(Term.self, from: source))
          }),
      ])
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(Int.self)
    parts.holds(Term.self)
  }
}

private final class Letter: Single {
  let next: Reply?
  init(next: Reply?) { self.next = next }
}

private final class Reply: Single {
  let next: Letter?
  init(next: Letter?) { self.next = next }
}

private final class Hour: Row {
  let first: Minute?
  let second: Minute?

  init(first: Minute?, second: Minute?) {
    self.first = first
    self.second = second
  }

  var row: Int { 1 + max(first.row, second.row) }

  static func arbitrary(from source: Source, byType: ByType) -> Hour {
    byType.record(Hour.self) {
      Hour(
        first: byType.draw(Minute?.self, from: source),
        second: byType.draw(Minute?.self, from: source))
    }
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(Minute?.self)
  }
}

private final class Minute: Single {
  let next: Second?
  init(next: Second?) { self.next = next }
}

private final class Second: Single {
  let next: Hour?
  init(next: Hour?) { self.next = next }
}

/// The contract's `nesting.cases`, which every edition's test holds to.
@Suite struct NestingTests {
  /// The longest row any of 4,000 draws of `type` holds.
  private func longest<T: Row>(_ type: T.Type) throws -> Int {
    try #require(sampled(any(type), seed: 7, count: 4_000).map(\.row).max())
  }

  @Test func aTypeThatHoldsItselfIsDrawnAsDeepAsTheContractSays() throws {
    var said: [String: Int] = [:]
    for each in try contractSection("nesting", "cases") {
      said[try #require(each["types"] as? String)] = try #require(each["longest"] as? Int)
    }
    #expect(
      said == [
        "a record of an integer and two optionals of itself": try longest(Branch.self),
        "a sum type of an integer, one of itself, and two of itself": try longest(Term.self),
        "two records, each of an optional of the other": try longest(Letter.self),
        "three records in a ring, each of one or two optionals of the next":
          try longest(Hour.self),
      ])
  }
}
