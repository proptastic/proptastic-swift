- **A step on a thread whose precondition fails where it's drawn is left off its thread.** Steps
  that draw from what the run has done draw a step on a thread on the state the first steps left;
  where its precondition didn't hold there, it was kept on its thread with no arguments, shown in
  `shrunk steps:` and pinned without them. It's now left off, its flag, part and pick still read,
  as Java has it.
