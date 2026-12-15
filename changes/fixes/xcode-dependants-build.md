- **A package that depends on proptastic builds under `xcodebuild`.** Xcode builds a dependency
  with `-suppress-warnings`, which proptastic's warnings-as-errors setting conflicted with, so
  `xcodebuild test` stopped before compiling a test. The setting now holds only in proptastic's
  own builds.
