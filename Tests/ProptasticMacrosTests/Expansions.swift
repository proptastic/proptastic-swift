// The sources the macro tests expand, and what each expands to, too long to sit in a test.

/// What `aStructIsDrawnFieldByFieldByKeyPath` expands.
let tradeSource = """
  @Arbitrary
  public struct Trade {
    let side: Side
    var quantity: UInt32 = 1
    let venue = "XLON"
    var limit: Int? { willSet {} didSet {} }
    var total: Int { 2 }
    var spare: Int { get { 1 } set {} }
    static var fee = 1
    lazy var cache = 0
    let (a, b) = (1, 2)
    func double() -> Int { 2 }
  }
  """

/// What it expands to.
let tradeExpanded = #"""
  public struct Trade {
    let side: Side
    var quantity: UInt32 = 1
    let venue = "XLON"
    var limit: Int? { willSet {} didSet {} }
    var total: Int { 2 }
    var spare: Int { get { 1 } set {} }
    static var fee = 1
    lazy var cache = 0
    let (a, b) = (1, 2)
    func double() -> Int { 2 }
  }

  extension Trade: Proptastic.Arbitrary {
      public static func arbitrary(
        from source: Proptastic.Source, byType: Proptastic.ByType
      ) -> Self {
        byType.record(Self.self) {
            Self(side: byType.field(\Trade.side, from: source), quantity: byType.field(\Trade.quantity, from: source), limit: byType.field(\Trade.limit, from: source))
        }
      }
      public static func holds(_ parts: inout Proptastic.Parts) {
        parts.holds(\Trade.side)
        parts.holds(\Trade.quantity)
        parts.holds(\Trade.limit)
      }
  }
  """#

/// What `anEnumIsOneOfItsCasesEachDrawnByType` expands.
let expressionSource = """
  @Arbitrary
  indirect enum Expression {
    case number(UInt8), zero
    case sum(_ left: Expression, right: Expression)
    case negated(Expression)
    var depth: Int { 0 }
  }
  """

/// What it expands to.
let expressionExpanded = #"""
  indirect enum Expression {
    case number(UInt8), zero
    case sum(_ left: Expression, right: Expression)
    case negated(Expression)
    var depth: Int { 0 }
  }

  extension Expression: Proptastic.Arbitrary {
      static func arbitrary(
        from source: Proptastic.Source, byType: Proptastic.ByType
      ) -> Self {
        byType.oneOf(Self.self, from: source, [
        Proptastic.Variant(holds: { parts in
                      parts.holds(UInt8.self)
                  }, draw: { source, byType in
                      .number(byType.draw(UInt8.self, from: source))
                  }),
        Proptastic.Variant(holds: { _ in
                  }, draw: { _, _ in
                      .zero
                  }),
        Proptastic.Variant(holds: { parts in
                      parts.holds(Expression.self)
                      parts.holds(Expression.self)
                  }, draw: { source, byType in
                      .sum(byType.draw(Expression.self, from: source), right: byType.draw(Expression.self, from: source))
                  }),
        Proptastic.Variant(holds: { parts in
                      parts.holds(Expression.self)
                  }, draw: { source, byType in
                      .negated(byType.draw(Expression.self, from: source))
                  }),
            ])
      }
      static func holds(_ parts: inout Proptastic.Parts) {
        parts.cases(4)
        parts.holds(UInt8.self)
        parts.holds(Expression.self)
      }
  }
  """#
