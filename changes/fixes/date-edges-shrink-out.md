- **A date found at a calendar edge shrinks out of its class to a day nearer the anchor, as Java
  and Rust do.** A day drawn as an edge didn't say the choices that draw it plainly, nor a plain
  day the edge it is, so a shrink stayed among the edges and stopped at a month end that the
  nearest failing day wasn't: `day.plus(1, .month).plus(-1, .month) == day` at seed 0x5eed
  shrank to 1997-05-31, not 2001-01-29. Each seed draws what it drew, but a date, date-time or
  serial found at an edge may now shrink further, so a printed rerun line can end on a nearer
  counterexample than it did.
