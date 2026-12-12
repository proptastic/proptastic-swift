- **A property in Swift: `forAll(…)…check { … }`.** Inside a Swift Testing `@Test`, `await
  forAll(digits).example(7).tries(50).check { digit in #expect(…) }` checks the pinned examples,
  then random tries drawn from a seed keyed on the test's name, and reports the first failing input
  once, at the property's line, with the seed. A try fails by throwing or by recording an issue,
  and `try assume(…)` skips one. Shrinking and the full report come next.
