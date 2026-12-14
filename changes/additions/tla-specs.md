- **`.follows(spec(…))`: a stateful test follows a TLA+ spec.** In place of `.check()`, each step
  the code takes must reach a state the spec's step for that action and those arguments reaches,
  read from the graph TLC dumped, `models/tla/<name>.dot`, and a step that changes nothing passes
  only where the spec has no such step. A failure shrinks as any does and says `step N is not one
  spec <name> allows`, what the spec allowed, what the code did, and what differs. A pass names the
  spec with its version, the states and edges reached, each action's steps and the share that left
  the model, and fails when an action never came up unless `.unreachable(action, reason)` says why.
