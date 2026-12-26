@testable import Proptastic

/// The types as a person has them, drawn by hand as `@Arbitrary` would draw them.
indirect enum AnySystemFType: Arbitrary {
  case top
  case variable(UInt32)
  case arr(AnySystemFType, AnySystemFType)
  case all(AnySystemFType, AnySystemFType)

  var type: SystemFType {
    switch self {
    case .top: .top
    // One past an `Int32` is bound by nothing, as the most an `Int32` holds isn't either.
    case .variable(let number): .variable(Int32(clamping: number))
    case .arr(let from, let result): .arr(from.type, result.type)
    case .all(let bound, let body): .all(bound.type, body.type)
    }
  }

  static func arbitrary(from source: Source, byType: ByType) -> AnySystemFType {
    byType.oneOf(
      AnySystemFType.self, from: source,
      [
        Variant(holds: { _ in }, draw: { _, _ in .top }),
        Variant(
          holds: { parts in parts.holds(UInt32.self) },
          draw: { source, byType in .variable(byType.draw(UInt32.self, from: source)) }),
        pair(AnySystemFType.arr), pair(AnySystemFType.all),
      ])
  }

  /// The case `make` makes of two types.
  private static func pair(
    _ make: @escaping (AnySystemFType, AnySystemFType) -> AnySystemFType
  ) -> Variant<AnySystemFType> {
    Variant(
      holds: { parts in parts.holds(AnySystemFType.self) },
      draw: { source, byType in
        make(
          byType.draw(AnySystemFType.self, from: source),
          byType.draw(AnySystemFType.self, from: source))
      })
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(UInt32.self)
    parts.holds(AnySystemFType.self)
  }
}

/// The terms as a person has them, drawn by hand as `@Arbitrary` would draw them.
indirect enum AnySystemFTerm: Arbitrary {
  case variable(UInt32)
  case abs(AnySystemFType, AnySystemFTerm)
  case app(AnySystemFTerm, AnySystemFTerm)
  case typeAbs(AnySystemFType, AnySystemFTerm)
  case typeApp(AnySystemFTerm, AnySystemFType)

  var term: SystemFTerm {
    switch self {
    case .variable(let number): .variable(Int32(clamping: number))
    case .abs(let from, let body): .abs(from.type, body.term)
    case .app(let function, let argument): .app(function.term, argument.term)
    case .typeAbs(let bound, let body): .typeAbs(bound.type, body.term)
    case .typeApp(let function, let type): .typeApp(function.term, type.type)
    }
  }

  static func arbitrary(from source: Source, byType: ByType) -> AnySystemFTerm {
    byType.oneOf(
      AnySystemFTerm.self, from: source,
      [
        Variant(
          holds: { parts in parts.holds(UInt32.self) },
          draw: { source, byType in .variable(byType.draw(UInt32.self, from: source)) }),
        pair(AnySystemFTerm.abs), pair(AnySystemFTerm.app), pair(AnySystemFTerm.typeAbs),
        pair(AnySystemFTerm.typeApp),
      ])
  }

  /// The case `make` makes of two parts.
  private static func pair<One: Arbitrary, Other: Arbitrary>(
    _ make: @escaping (One, Other) -> AnySystemFTerm
  ) -> Variant<AnySystemFTerm> {
    Variant(
      holds: { parts in
        parts.holds(One.self)
        parts.holds(Other.self)
      },
      draw: { source, byType in
        make(byType.draw(One.self, from: source), byType.draw(Other.self, from: source))
      })
  }

  static func holds(_ parts: inout Parts) {
    parts.holds(UInt32.self)
    parts.holds(AnySystemFType.self)
    parts.holds(AnySystemFTerm.self)
  }
}
