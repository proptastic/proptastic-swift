// snippet: combine
/// Fruit by name, with how many of each.
public typealias Basket = [String: Int]

/// Everything in both baskets.
public func combine(_ mine: Basket, _ yours: Basket) -> Basket {
  mine.merging(yours) { _, theirs in theirs }
}
// end snippet

// snippet: split
/// Each person's share of the bill, in cents.
public func split(_ totalInCents: Int, among people: Int) -> [Int] {
  Array(repeating: totalInCents / people, count: people)
}
// end snippet

// snippet: shipping
/// The postage for a parcel of `weightInGrams`.
public func costInCents(_ weightInGrams: Int) -> Int {
  if weightInGrams <= 1_000 {
    return 400
  }
  if weightInGrams <= 5_000 {
    return 900
  }
  return 400 + 50 * (weightInGrams / 1_000)
}
// end snippet

// snippet: binary-search
/// Whether `sorted` holds `target`, halving the range it looks in each
/// time.
public func contains(_ sorted: [Int], _ target: Int) -> Bool {
  var low = 0
  var high = sorted.count - 1
  while low < high {
    let middle = (low + high) / 2
    let value = sorted[middle]
    if value == target {
      return true
    }
    if value < target {
      low = middle + 1
    } else {
      high = middle - 1
    }
  }
  return false
}
// end snippet
