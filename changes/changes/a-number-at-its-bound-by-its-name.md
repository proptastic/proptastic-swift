- **A number at its type's bound reads as the bound's name.** A whole number at its type's largest
  or least value, or 99 or fewer from it, prints as Swift names it, `UInt64.max`, `Int64.min + 2`,
  on the counterexample line and the pin line alike, where it printed `18446744073709551615`. One
  within one of a power of two from 2^17 prints in hex, its digits in fours: a `UInt64` of 2^32 − 1
  is `0xFFFF_FFFF`, pinned as `0xFFFF_FFFF as UInt64`. A number of five digits or fewer prints as
  before, and an event's `values` keep every number in decimal, a stateful test's steps included.
  The pin line still compiles to the value that failed. What a seed draws is unchanged (decision
  188).
