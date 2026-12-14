- **`Models.build()` and `Models.check()`: the models the tests follow, built before them.**
  `build()` writes each spec's state graph beside it, `models/tla/<M>.dot`, from the module
  proptastic's `Followed` writes, which adds the history variable `last` a stateful test needs, and
  runs `lake build` in `models/lean`; a spec past 10,000 states gets no graph. Run it from an
  executable of the package's own, `swift run Models`, before the tests: `.executableTarget(name:
  "Models", dependencies: [.product(name: "ProptasticModels", package: "proptastic")])`, its
  `main.swift` `try Models.build()` in a `do`, its `catch` printing the error to standard error and
  calling `exit(1)`. Call `check()` from a test, so `swift test` fails while a graph there isn't
  the one TLC dumps from its spec.
