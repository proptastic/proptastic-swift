- **`.inZones(…)` on `dateTimes()` and `instants()`, drawing a `ZonedDateTime`.** Each wall time
  is placed in a zone drawn from the domain given, after it: `dateTimes().inZones(offsets())` gives
  the same values on every machine. A `ZonedDateTime` holds the `Date` and the `TimeZone`, and a
  failure shows it as `java.time` does, `2001-01-01T05:30+05:30`, or with a region zone's name,
  `2001-10-28T01:30+01:00[Europe/London]`. A wall time the zone skips moves later by the gap; one
  it repeats takes the earlier offset, or the later as a drawn choice, so a counterexample shrinks
  to the earlier. Provisional, as in every edition.
