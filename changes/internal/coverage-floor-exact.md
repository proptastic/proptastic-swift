- **The line-coverage floor is held in whole lines.** `scripts/coverage.sh` compared the floor
  with the percentage rounded to one place, so 14214 of 14218 lines printed 100.0% and passed a
  floor of 100%. It now compares lines, and a run below the floor lists each line it missed as
  `file:line`. Its counters are atomic, as the tests run in parallel and a lost count left a line
  that ran at 0.
