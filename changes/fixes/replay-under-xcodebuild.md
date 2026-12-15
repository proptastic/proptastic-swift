- **A crash under xcodebuild is replayed and shrunk on its next run, and a stuck child is
  stopped.** The child that replayed a crashing try was xcodebuild's test runner started again
  inside xcodebuild's session, so it waited for xcodebuild to say what to run and the run never
  ended. Under xcodebuild a child is now the runner with the test bundle alone, outside the
  session, and proptastic runs the one test as the bundle loads. The runner's logged copy of a
  fatal error no longer gives each child a place of its own, so the try shrinks. And a child that
  runs two minutes without ending, anywhere, is stopped and the crash reported as not shrunk.
