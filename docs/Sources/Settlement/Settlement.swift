// "A type from another library": a desk's settlement code, on another package's dates.
import Time

// snippet: foreign-settle
/// The next business day: a day on, and past a Saturday.
public func settle(_ trade: Fixed<Day>) -> Fixed<Day> {
  var next = trade.nextDay
  if next.dayOfWeek == 7 {  // Saturday, on the Gregorian calendar
    next = next.nextDay
  }
  return next
}
// end snippet
