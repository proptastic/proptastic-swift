// "Dates and times": the Azure bug, a certificate's expiry a year on.
import Foundation

// snippet: valid-to
/// A year after it's issued: the same day and month, a year on.
public func validTo(_ issued: Date) -> Date? {
  var parts = utc.dateComponents([.year, .month, .day], from: issued)
  parts.year? += 1
  return utc.date(from: parts)
}
// end snippet
