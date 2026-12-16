// A calendar that forgets every 400th year, as the how-sure page has it. `leap-model` is the rule
// it should follow, as a model.

// snippet: calendar
/// Every fourth year is a leap year, but a century isn't.
public func isLeap(_ year: UInt32) -> Bool {
  year % 4 == 0 && year % 100 != 0
}
// end snippet
