- **`record(…)`: what a step on threads saw, which some order of the steps must give.** A step
  that records a value, `record(account.withdraw(60))`, has its answer under it in the
  interleaving, `→ true`, and each schedule's steps must fit some order that keeps real time,
  taken one at a time on a new state after the same first steps, every step ending as it did on
  its thread and every invariant holding (Wing and Gong's search). Otherwise the failure leads
  with `no order of the threads' steps, one at a time, gives what they saw`, then what each thread
  saw, the orders tried and where each stopped fitting, the furthest four and how many more, and
  which steps overlapped. A schedule whose steps ran as another's did isn't searched again.
