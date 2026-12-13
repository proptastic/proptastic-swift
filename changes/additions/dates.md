- **`dates()`, with `.excluding(.saturday, .sunday)` and `.on(…)`.** Foundation has no civil
  date, so a date is a `Date` at midnight UTC, from 1900 to 2100 unless bounded, about one try in
  five a calendar edge: a leap day, a month end, the ISO week-year's seam, a quarter end, and the
  days a business calendar turns on. `.excluding` takes weekdays, dates or a function, and is
  drawn by index, never filtered; a failure shrinks toward Monday 1 January 2001.
