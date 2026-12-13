/// The days a date domain draws from, each by its index, earliest first: every day of its range,
/// worked out from its ends, or the days `.excluding` and `.on` leave, listed once. A draw picks
/// an index, so no day is filtered away and no shrink leaves them (decision 79).
enum AllowedDays: Equatable {
  /// Every day from the first to the last: a range may hold billions.
  case every(first: Day, last: Day)
  /// The days a refinement left, in order.
  case listed([Day])

  /// The days from `first` to `last` that `allowed` keeps; none if it keeps none.
  static func listing(_ first: Day, _ last: Day, _ allowed: (Day) -> Bool) -> AllowedDays {
    .listed((first.number...last.number).lazy.map(Day.init).filter(allowed))
  }

  /// How many days there are.
  var count: Int64 {
    switch self {
    case .every(let first, let last): last.number - first.number + 1
    case .listed(let days): Int64(days.count)
    }
  }

  /// The day at `index`, from 0 to `count` less 1.
  func at(_ index: Int64) -> Day {
    switch self {
    case .every(let first, _): first.plus(index)
    case .listed(let days): days[Int(index)]
    }
  }

  /// The index of the day nearest `day`, the earlier of two as near.
  func nearest(_ day: Day) -> Int64 {
    switch self {
    case .every(let first, let last):
      return min(max(day, first), last).number - first.number
    case .listed(let days):
      let after = firstIndex(in: days, notBefore: day)
      if after < days.count && days[after] == day || after == 0 {
        return Int64(after)
      }
      if after == days.count {
        return Int64(days.count - 1)
      }
      let laterBy = days[after].number - day.number
      let soonerBy = day.number - days[after - 1].number
      return Int64(laterBy < soonerBy ? after : after - 1)
    }
  }

  /// Whether `day` is one of them.
  func has(_ day: Day) -> Bool {
    switch self {
    case .every(let first, let last): first <= day && day <= last
    case .listed(let days): binarySearch(days, day)
    }
  }

  /// The first day.
  var first: Day { at(0) }

  /// The last day.
  var last: Day { at(count - 1) }
}

/// The index of the first of `days`, in order, that isn't before `day`: their count if all are.
func firstIndex(in days: [Day], notBefore day: Day) -> Int {
  var low = 0
  var high = days.count
  while low < high {
    let middle = (low + high) / 2
    if days[middle] < day {
      low = middle + 1
    } else {
      high = middle
    }
  }
  return low
}

/// Whether `day` is among `days`, which are in order.
func binarySearch(_ days: [Day], _ day: Day) -> Bool {
  let index = firstIndex(in: days, notBefore: day)
  return index < days.count && days[index] == day
}
