- **The rerun line under xcodebuild runs as printed.** It left the scheme and destination as `…`,
  so it couldn't be run until a person filled them in. It now names the scheme, the test plan
  where it isn't the scheme's own, and the run destination by its device's id, as xcodebuild
  tells the test: `xcodebuild test -scheme App -destination 'id=…' -only-testing:'…'`, run where
  xcodebuild ran. Where xcodebuild doesn't say them, the `…` stays.
