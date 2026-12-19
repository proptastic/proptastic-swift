@_exported import Proptastic

/// Makes a struct or an enum `Arbitrary`, so `any(T.self)` draws it (R5).
///
/// A struct is drawn field by field, each stored property by its type in the order declared, and
/// made with its memberwise initializer; a `let` with a value of its own isn't drawn. Each field
/// is named by its key path, so `.with(\Trade.quantity, …)` gives it a domain of its own wherever
/// a `Trade` is drawn (E25).
///
/// An enum is one of its cases in the order declared, each as likely, the first the simplest, as
/// `oneOf` picks; a case's associated values are drawn by type. An enum that holds itself, as an
/// `indirect` tree does, picks only the cases that don't once it's 4 levels deep, and a collection
/// of it draws fewer elements the deeper it is, so every draw ends.
///
/// ```swift
/// @Arbitrary
/// enum Side { case buy, sell }
///
/// @Arbitrary
/// struct Trade {
///   let side: Side
///   let quantity: UInt32
/// }
///
/// let trades = any(Trade.self).with(\Trade.quantity, integers(UInt32.self).atLeast(1))
/// await forAll(trades).check { trade in #expect(trade.quantity >= 1) }
/// ```
@attached(extension, conformances: Proptastic.Arbitrary, names: named(arbitrary), named(holds))
public macro Arbitrary() =
  #externalMacro(module: "ProptasticMacrosPlugin", type: "ArbitraryMacro")
