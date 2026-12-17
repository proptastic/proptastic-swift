// The trades and orders the domains guide draws.
import ProptasticMacros

/// Which way a trade goes.
@Arbitrary
enum Side {
  case buy, sell
}

// snippet: trade-record
@Arbitrary
struct Trade {
  let symbol: String
  let side: Side
  let quantity: Int32
  let priceInCents: Int32

  /// The quantity times the price, wrapping round past `Int32`'s ends.
  var valueInCents: Int32 { quantity &* priceInCents }
}
// end snippet

// snippet: order
/// An order to buy: at whatever the market asks, or at a limit or less.
@Arbitrary
enum Order {
  case market(symbol: String, quantity: Int32)
  case limit(
    symbol: String,  // what to buy
    quantity: Int32,  // how many shares
    limitInCents: Int32  // the most it pays a share
  )

  var symbol: String {
    switch self {
    case .market(let symbol, _), .limit(let symbol, _, _): symbol
    }
  }

  var described: String {
    switch self {
    case .market(let symbol, let quantity):
      "buy \(quantity) \(symbol) at market"
    case .limit(let symbol, let quantity, let limitInCents):
      "buy \(quantity) \(symbol) at \(limitInCents) cents or less"
    }
  }
}
// end snippet
