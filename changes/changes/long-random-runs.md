- **A run of very many random tries holds little memory.** It kept each try's choices, to run ten of
  them again and warn where one goes differently. A run of 200,000 tries of a stateful test held
  148 MB for it. It now keeps at most 1,000, spread evenly over the run, and the ten come from
  those. A run of up to 1,000 tries is as it was.
