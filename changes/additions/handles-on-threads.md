- **Steps on threads draw handles and from the state.** Steps that take a handle or `fromState`
  in an argument's place now run under `.threads(n)` (decision 109): a try's first schedule draws
  its run as it takes the first steps on its own state, so each step a thread takes draws from the
  handles and the state the first steps left, and each step is taken once on that schedule
  (decision 167). Every schedule after it, and each order the threads' answers are checked
  against, takes the same steps again on a new state, with handles of its own. A step whose
  precondition doesn't hold of the state it's drawn on draws nothing and is skipped, first or on a
  thread, so a domain from the state can rely on it.
