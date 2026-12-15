// The quickstart's code, as a reader's package has it: a sort that loses repeated numbers.

// snippet: quickstart-sort
/// The numbers, smallest first.
public func sort(_ numbers: [Int]) -> [Int] {
  Array(Set(numbers)).sorted()
}
// end snippet
