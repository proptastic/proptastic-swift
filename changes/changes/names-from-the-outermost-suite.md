- **An event names a property from its outermost suite.** An event's `property` was the test's
  name alone, `keepsSizeDeep()`, so two tests of one name in different suites shared it; it's now
  the suites, outermost first, then the test, `Outer.Inner/keepsSizeDeep()`, and an XCTest
  method's class, `XCOuter.XCInner/testKeepsSize`. A test in no suite keeps its name alone. Only
  that text changes: the id, what a seed draws, saved counterexamples and the corpus are as they
  were (decision 180).
