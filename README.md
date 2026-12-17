# proptastic for Swift

Property-based testing that reads the same in every language: the Swift edition of
[proptastic](https://github.com/proptastic/proptastic).

```swift
@Test func sortingKeepsEveryElement() async {
  await forAll(lists(integers(Int.self)))
    .example([0, 0])
    .check { xs in #expect(xs.sorted().count == xs.count) }
}
```

When a check fails, proptastic shrinks the input to the smallest one that still fails and prints
it with the seed that reproduces it, the same way the Java and Rust editions do.

Add it to a package's dependencies, and its `Proptastic` product to the test target:

```swift
.package(url: "https://github.com/proptastic/proptastic-swift.git", from: "1.2.0")
```

What changes from one release to the next is in [CHANGELOG.md](CHANGELOG.md).

- Swift 6.2 and later; macOS 15, iOS 18 and Linux.
- Swift Testing and XCTest.

Working on it: [AGENTS.md](AGENTS.md), and `just start-here`.

Licensed under the Apache License 2.0.
