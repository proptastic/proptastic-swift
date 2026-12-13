extension CalendarEdges {
  /// The edges a business calendar adds once days are left out: each month's first and last
  /// allowed days, where a roll back keeps the month; the allowed days either side of a run of
  /// left-out days; and the allowed days whose next day, or the day after, is left out or in the
  /// next month, the shape of settling at T+1 or T+2.
  static func business(_ days: [Day]) -> [Set<Day>] {
    var monthEnds = Set<Day>()
    var aroundGaps = Set<Day>()
    var settling = Set<Day>()
    for (at, day) in days.enumerated() {
      let firstOfMonth = at == 0 || !sameMonth(days[at - 1], day)
      let lastOfMonth = at + 1 == days.count || !sameMonth(days[at + 1], day)
      if firstOfMonth || lastOfMonth {
        monthEnds.insert(day)
      }
      if at > 0 && day.number - days[at - 1].number > 1 {
        aroundGaps.formUnion([days[at - 1], day])
      }
      if crosses(days, day) {
        settling.insert(day)
      }
    }
    return [monthEnds, aroundGaps, settling]
  }

  /// Whether `one` and `other` are in the same month of the same year.
  static func sameMonth(_ one: Day, _ other: Day) -> Bool {
    let (oneCivil, otherCivil) = (one.civil, other.civil)
    return oneCivil.year == otherCivil.year && oneCivil.month == otherCivil.month
  }

  /// Whether the day after `day`, or the one after that, is left out or in the next month: a day
  /// past the last allowed day is neither, as nothing says what it would be.
  static func crosses(_ days: [Day], _ day: Day) -> Bool {
    for ahead in Int64(1)...2 {
      let next = day.plus(ahead)
      if next > days[days.count - 1] {
        return false
      }
      if !binarySearch(days, next) || next.civil.month != day.civil.month {
        return true
      }
    }
    return false
  }
}
