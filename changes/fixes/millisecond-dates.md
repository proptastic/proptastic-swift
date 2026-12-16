- **A time on a grid of milliseconds is the `Date` its millisecond reads as.**
  `dateTimes().every(.milliseconds(1))` added a day's seconds to the time's, rounding twice, so a
  drawn `Date` could be a `Double` off the one `k / 1_000` seconds reads as: 00:59:21.358 on 31
  December 2000 was -82838.64199999999 seconds from 2001, not -82838.642, and a round trip through
  a value kept to the millisecond failed now and then. Each drawn date-time and time is now the
  `Date` nearest it, rounded once, so a later time is still never a sooner `Date`.
