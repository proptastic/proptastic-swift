- **A property whose Lean model isn't built is skipped, not failed, off CI.** Where Lean isn't
  installed or `lake build` hasn't run, a property following `lean(…)` makes no tries, writes no
  event, and says one line naming the model, its program and `lake build`: Swift Testing cancels
  the test from Swift 6.3, which it reports as skipped, and on Swift 6.2 records the line as a
  known issue, so the test passes with it shown. Under XCTest, which skips a test only by an error
  its method throws, the line is the test's output and the test passes. Under `CI` it fails as
  before, so a pipeline can't go green with a model unchecked;
  `PROPTASTIC_MODEL_UNAVAILABLE_SKIP=on` or `off` chooses either way, and any other value is
  refused. A model that starts and then goes wrong, and a `command(…)` model that can't start, still
  fail.
