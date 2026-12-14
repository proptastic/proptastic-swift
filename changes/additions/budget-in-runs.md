- **`PROPTASTIC_BUDGET` bounds a run's tries.** Before each try, a run past its budget stops, and
  the property is judged on the tries it made: a pass then says `proptastic: <test> passed 40 of
  1,000 tries before its budget of 2s ran out` on standard error, and its event's `budget` is the
  budget as said, as the manifest's is (decision 131). Stateful tests and steps on threads stop
  the same way. Before, only a coverage-guided search read the budget, so the CLI's rounds ran
  every try they asked for.
