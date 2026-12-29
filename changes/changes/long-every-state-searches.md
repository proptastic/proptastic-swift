- **A long search of every state is far faster, and holds far less.** Past 100,000 runs,
  `.inEveryState(…)` has a run walk on to the next step not yet taken, in place of starting another:
  a shop of up to 100 gold, 80,601 states, takes two and a half minutes and 160 MB, where it ran out
  of memory past 9 GB. It visits the same states, and a failure still takes the fewest steps
  (decision 225).
