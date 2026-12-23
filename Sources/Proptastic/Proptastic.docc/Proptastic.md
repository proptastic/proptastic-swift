# ``Proptastic``

Say what must hold for every input, and proptastic finds the input where it doesn't.

## Overview

An example-based test checks the inputs you thought of, and the bug is often in one you didn't.
A property says what must hold for every input, and proptastic draws input after input, shrinks a
failure to the smallest input that still fails, prints the line that pins it as an example, and
gives you the seed that replays it.

This is the Swift edition of proptastic, for Swift Testing and XCTest, built to the one contract
the Java and Rust editions keep. The guides, the cheatsheet and every edition's side of each page
are at [docs.proptastic.io](https://docs.proptastic.io/).

### A property in Swift

Add the package to your `Package.swift`, and its `Proptastic` product to your test target:

<!-- lines of snippet: install-manifest -->
```swift
.package(
  url: "https://github.com/proptastic/proptastic-swift.git", from: "1.2.0")
```

<!-- lines of snippet: install-manifest -->
```swift
.product(name: "Proptastic", package: "proptastic-swift"),
```

It needs Swift 6.2 or later, and runs on macOS 15 and Linux; it builds for iOS 18 and Apple's other
systems too, without what starts another program: see Platforms, below. A property is a chain inside
a plain `@Test`, so `swift test` and Xcode run it as they run any other test. Here is a sort, in
`Sources/Sort/Sort.swift`, that goes through a set on the way, and a set keeps one of each:

<!-- snippet: quickstart-sort -->
```swift
/// The numbers, smallest first.
public func sort(_ numbers: [Int]) -> [Int] {
  Array(Set(numbers)).sorted()
}
```

Its test, in `Tests/SortTests/SortTests.swift`, checks one example, and the example passes.
Beside it, a property says that sorting keeps a list's size, for every list:

<!-- snippet: quickstart-test quickstart-property -->
```swift
import Proptastic
import Sort
import Testing

struct SortTests {
  @Test func sortsThreeNumbers() {
    #expect(sort([3, 1, 2]) == [1, 2, 3])
  }

  @Test func sortKeepsSize() async {
    let ints = lists(integers(Int.self))
    await forAll(ints).check { xs in #expect(sort(xs).count == xs.count) }
  }
}
```

It fails with the check's own message, then which property failed and how, the smallest input
that fails, the `.example(…)` that pins it, and the command that runs it again from its seed:

<!-- capture: docs/output/quickstart/first.txt -->
```text
✘ Test sortKeepsSize() recorded an issue at SortTests.swift:12:1: Issue recorded
↳ Expectation failed: (sort(xs).count → 1) == (xs.count → 2)

  sortKeepsSize() failed after 4 tries (seed 0x5eed)
    shrunk counterexample: [0, 0]
                   pin it: .example([0, 0])
                    rerun: PROPTASTIC_SEED=0x5eed swift test --filter 'SortTests.SortTests/sortKeepsSize\('
```

Two equal numbers sort to one. Paste the `pin it` line after `forAll(…)` and that input runs
first, every time. Under XCTest, a test class inherits ``PropertyTestCase``, and an `XCTAssert…`
inside `check` fails the try.

### Running it

Your build runs your properties with nothing else: `swift test`, or Xcode's test action. The
`rerun` line a failure prints is the command that runs that one property again, from its seed.
The `proptastic` command runs them through the package's own build too, and pins a
counterexample for you: [Install](https://docs.proptastic.io/getting-started/install/) has it.

### Platforms

proptastic runs in full on macOS 15 and Linux, and its own tests run there. It builds for iOS 18,
tvOS 18, watchOS 11 and visionOS 2, for tests run in a simulator or on a device, and CI holds it
to that; its own tests don't run there yet. Those systems let an app start no other program, so
there TLC, a Lean or command model, and replaying a crash in a child process each say they can't
when asked, and a crash is reported unshrunk. Android builds the same way, with the same parts
left out. WebAssembly isn't supported: WASI has no processes, signals or threads, and proptastic
names a crash by its signal and runs steps on threads.

## Topics

### Writing a property

- ``forAll(_:fileID:filePath:line:)->Property<(D).Value>``
- ``forAll(_:fileID:filePath:line:)->Property<D.Value>``
- ``Property``
- ``assume(_:)``
- ``PropertyTestCase``

### Running it

- ``Property/check(_:)``
- ``Property/example(_:)``
- ``Property/examples(_:)``
- ``Property/via(_:)``
- ``Property/tries(_:)``
- ``Property/seed(_:)``
- ``Property/id(_:)``
- ``Property/exhaustively()``
- ``Property/allow(_:_:)``
- ``Seed``

### Checking laws

- ``Property/checkEquals()``
- ``Property/checkOrdering()``
- ``Property/checkOrdering(_:)``

### Telling the tries apart

- ``classify(_:_:)``
- ``require(_:_:_:sourceLocation:)``
- ``target(_:_:sourceLocation:)``

### Numbers and truth

- ``integers()``
- ``integers(_:)``
- ``doubles()``
- ``floats()``
- ``decimals()``
- ``booleans()``
- ``Integers``
- ``Doubles``
- ``Decimals``
- ``Booleans``

### Text and bytes

- ``strings()``
- ``numerals()``
- ``bytes()``
- ``uuids()``
- ``Strings``
- ``Matching``
- ``Numerals``
- ``Bytes``
- ``InBase64``
- ``InHex``
- ``NonCanonical``
- ``Uuids``

### Collections and choices

- ``lists(_:)``
- ``sets(_:)``
- ``maps(_:_:)``
- ``optionals(_:)``
- ``elements(_:_:)``
- ``elements(_:)``
- ``oneOf(_:)``
- ``weighted(_:_:)``
- ``Lists``
- ``Sets``
- ``Maps``
- ``Optionals``
- ``Elements``
- ``OneOf``
- ``Weighted``
- ``SizedDomain``

### Dates and times

- ``dates()``
- ``times()``
- ``dateTimes()``
- ``instants()``
- ``durations()``
- ``offsets()``
- ``zones()``
- ``Dates``
- ``Times``
- ``DateTimes``
- ``Durations``
- ``Offsets``
- ``Zones``
- ``InZones``
- ``ZonedDateTime``

### Domains of your own

- ``Domain``
- ``IntoDomain``
- ``domain(_:)``
- ``domain(_:into:)``
- ``Source``
- ``Made``
- ``Map``
- ``Filter``
- ``FlatMap``
- ``Edges``
- ``Excluding``
- ``Named``
- ``WrittenAs``
- ``Ranged``
- ``Sizing``
- ``WrittenRange``

### Values by their type

- ``any(_:)``
- ``Arbitrary``
- ``Arbitraries``
- ``ByType``
- ``Parts``
- ``Variant``

### Steps

- ``steps(_:)``
- ``steps(_:_:take:)``
- ``Steps``
- ``forAll(_:fileID:filePath:line:)->StatefulProperty<S>``
- ``StatefulProperty``
- ``Argument``
- ``fromState(_:)``
- ``handles(_:of:)``
- ``Handles``
- ``handle(_:_:)``
- ``KeptHandle``
- ``step(_:_:)``
- ``Step``

### Steps on threads

- ``ThreadedProperty``
- ``thread(_:)``
- ``first(_:)``
- ``Part``
- ``record(_:)``
- ``lock(_:)``

### Models

- ``Model``
- ``command(_:_:)``
- ``lean(_:)``
- ``lean(_:_:)``
- ``spec(_:graph:variables:within:)``
- ``Spec``
- ``TLAValue``

### Settings

- ``Settings``
- ``Setting``
- ``SettingError``
