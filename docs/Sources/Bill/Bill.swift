// A bill split between friends, as proptastic.io's first example has it: each pays a share, in
// cents.

// snippet: bill
/// Each person's share of the bill, in cents.
public func split(_ totalInCents: Int, between people: Int) -> [Int] {
  Array(repeating: totalInCents / people, count: people)
}
// end snippet
