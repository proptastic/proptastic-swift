- **A shrunk failure says which values didn't matter.** After shrinking, each draw is drawn afresh
  20 times with the others held, and one that fails as the counterexample did whatever its value
  is named in a `fails for any:` fact between the counterexample and `pin it`, and in the event's
  `failsForAny`. `PROPTASTIC_REDRAWS` sets how many times, and `0` turns the check off.
