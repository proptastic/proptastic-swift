- **A try that crashes a search names the search's try.** Each try of a coverage-guided search
  is written to its running file with the search's seed and its number in the search, so when it
  traps and ends the test binary, the replay reports it as
  `crashed on try 2,400 of a search (seed 0x…)`, its event counting those tries.
  `proptastic fuzz` replays such a crash and reports it as the search's find.
