- **Region zones, and the hours their clocks change: `zones()`.** `dateTimes().inZones(zones())`
  draws London, New York, Kathmandu and ten more, and about one try in five lands a second, an hour
  or a day either side of a change of offset, where code that adds hours on the wall clock is
  wrong. A failure names the version of the tz database its zone's rules came from, `tzdb: 2026e`,
  and one saved under another version says so when it fails again.
