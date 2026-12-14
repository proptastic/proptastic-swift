- **Steps on threads compare the state they leave when it's `Equatable`.** The state the threads
  left must equal, by its `==`, the state some order of the steps, one at a time, leaves, so a
  lost update is found even in steps that record nothing: the failure says `and the state ends
  as …` and `the threads left: …`, each by the state's `description`. The search keeps the states
  it has searched from, by the steps done and the state's hash where it's `Hashable`, else by its
  `==`, and doesn't search from one twice; a schedule whose steps ran as another's, leaving an
  equal state, isn't searched again. A state that isn't `Equatable` isn't compared or cached.
