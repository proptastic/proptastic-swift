// The calendar with the rule written whole: a module of its own, so the page shows it as the
// reader's `Calendar.swift` has it.

// snippet: how-sure-fixed
/// Every fourth year, but not a century, unless it's every 400th.
public func isLeap(_ year: UInt32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}
// end snippet
