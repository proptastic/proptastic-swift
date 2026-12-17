- **A pass on threads says what it searched, and how sure it is.** Steps on threads that passed
  printed nothing, so a pass couldn't be told from steps that never ran. It now prints the line
  Java and Rust print, `passed on 2 threads, 101 runs (every schedule with up to 2 preemptions:
  2,554) · no deadlock · held "never overdrawn" · each fits an order of its steps, one at a time`,
  then the `how sure:` line over the random runs (decision 40). A run cut short by the cap on
  schedules claims only the bounds it searched in full. A pass's claim, a model's too, is painted
  where colour is on, as a failure is.
