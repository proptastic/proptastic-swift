- **A test holds how a `ZonedDateTime` in UTC is shown.** Foundation reads `TimeZone(identifier:
  "UTC")` and `"GMT"` as the zone of offset zero, on Linux and macOS alike, equal to the one
  `offsets()` draws, so a zoned value in either shows as `2001-01-01T00:00Z`, as Java shows one at
  `ZoneOffset.UTC`; `Etc/UTC` is a region and shows `2001-01-01T00:00Z[Etc/UTC]`.
