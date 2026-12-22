# proptastic for Swift

<img src=".github/pom.webp" alt="Pom, proptastic's pomegranate mascot, looking determined" width="150" align="right">

*Say what must hold for every input, and proptastic finds the input where it doesn't.*

[![CI](https://github.com/proptastic/proptastic-swift/actions/workflows/ci.yml/badge.svg)](https://github.com/proptastic/proptastic-swift/actions/workflows/ci.yml)
[![Docs](https://img.shields.io/badge/docs-docs.proptastic.io-blue)](https://docs.proptastic.io/)
[![Licence](https://img.shields.io/badge/licence-Apache%202.0-blue)](LICENSE)

An example-based test checks the inputs you thought of, and the bug is often in one you didn't.
A property says what must hold for every input, and proptastic draws input after input, shrinks a
failure to the smallest input that still fails, prints the line that pins it as an example, and
gives you the seed that replays it.

This repository holds two things:

- **The Swift library,** the product `Proptastic`, for Swift Testing and XCTest, with
  `ProptasticMacros`, `ProptasticSync`, `ProptasticModels`, `ProptasticIdentifiers`,
  `ProptasticSerials`, `ProptasticPaths` and `ProptasticInternet` beside it. It's the Swift
  edition of proptastic, built to the one contract every edition keeps.
- **The Swift the documentation shows,** in [docs/](docs/): a package of its own that compiles
  and runs every snippet, and holds every failure a page prints to what the property prints now.

**[Documentation](https://docs.proptastic.io/)** ·
[Editions](https://docs.proptastic.io/editions/) ·
[Quickstart](https://docs.proptastic.io/getting-started/quickstart/) ·
[Cheatsheet](https://docs.proptastic.io/cheatsheet/) ·
[Test frameworks](https://docs.proptastic.io/guides/test-frameworks/)

## A property in Swift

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
systems too, without what starts another program: see [Platforms](#platforms). A property is a chain
inside a plain `@Test`, so `swift test` and Xcode run it as they run any other test. Here is a sort
that goes through a set on the way, and a set keeps one of each:

<!-- snippet: quickstart-sort -->
```swift title="Sources/Sort/Sort.swift"
/// The numbers, smallest first.
public func sort(_ numbers: [Int]) -> [Int] {
  Array(Set(numbers)).sorted()
}
```

Its test checks one example, and the example passes. Beside it, a property says that sorting
keeps a list's size, for every list:

<!-- snippet: quickstart-test quickstart-property -->
```swift title="Tests/SortTests/SortTests.swift"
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
that fails, the `.example(…)` that pins it, and the command that runs it again from its seed. This
is the docs' quickstart, as [first.txt](docs/output/quickstart/first.txt) holds it:

<!-- capture: docs/output/quickstart/first.txt -->
```text title="swift test"
✘ Test sortKeepsSize() recorded an issue at SortTests.swift:12:1: Issue recorded
↳ Expectation failed: (sort(xs).count → 1) == (xs.count → 2)

  sortKeepsSize() failed after 4 tries (seed 0x5eed)
    shrunk counterexample: [0, 0]
                   pin it: .example([0, 0])
                    rerun: PROPTASTIC_SEED=0x5eed swift test --filter 'SortTests.SortTests/sortKeepsSize\('
```

Two equal numbers sort to one. Paste the `pin it` line after `forAll(…)` and that input runs
first, every time. Under XCTest, a test class inherits `PropertyTestCase`, and an `XCTAssert…`
inside `check` fails the try. The [Quickstart](https://docs.proptastic.io/getting-started/quickstart/)
goes on to the fix, and [Test frameworks](https://docs.proptastic.io/guides/test-frameworks/)
has XCTest.

## Running it

Your build runs your properties with nothing else: `swift test`, or Xcode's test action. The
`rerun` line a failure prints is the command that runs that one property again, from its seed.

## One library, one command

proptastic is a library your tests call, with an edition for each language, and a command,
`proptastic`, which runs any of them through the project's own build. From its 1.2.1, it runs a
Swift package's properties on SwiftPM, and an Xcode project's with `xcodebuild`:

```sh
proptastic run                      # run the properties, with the settings asked for
proptastic explain                  # what the last run knows of each property
proptastic example                  # the counterexamples waiting to be kept
proptastic fuzz --for=30m           # search for longer
```

When one fails, its `rerun` line and the `Next:` line are the command that runs it alone, from
the same seed, and `proptastic example` pins the counterexample in the property's chain for you.
Its source is [proptastic-rs](https://github.com/proptastic/proptastic-rs).
[Editions](https://docs.proptastic.io/editions/) lists the editions.

## Install

The library is the two lines of `Package.swift` above, and SwiftPM or Xcode fetches it with the
rest of your dependencies. Its
[API reference on the Swift Package Index](https://swiftpackageindex.com/proptastic/proptastic-swift/documentation)
documents every public declaration: main's until 1.3.0, the first release the index builds it for,
then each release's. On macOS or Linux, the command's installer puts its latest release in
`~/.proptastic` and links `proptastic` into `~/.local/bin`:

```sh
curl -fsSL https://proptastic.io/install.sh | sh
```

On Windows, in PowerShell:

```powershell
irm https://proptastic.io/install.ps1 | iex
```

Each checks the download against the release's `SHA256SUMS`. Run it again to update; remove the
two directories to uninstall. [Install](https://docs.proptastic.io/getting-started/install/) has
the details.

## Status

The Swift edition runs under Swift Testing or XCTest, on SwiftPM or Xcode, with Swift 6.2 or
later, on the platforms below. It checks properties of values, of steps and of threads,
shrinks what fails, tries a saved counterexample first, and prints a failure for people and one
for coding agents. Its first release, 1.2.0, has what the Java and Rust editions' 1.2.0 have but
`zones()`, `bytes().inBase64()`, `.inHex()` and `.nonCanonical()`, which come in 1.3.0; from
1.3.0 the three editions release together. [CHANGELOG.md](CHANGELOG.md) says what each release
changed, and the changes waiting for the next are in [changes/](changes/).
[Compatibility](https://docs.proptastic.io/reference/compatibility/) says what each release keeps
from the one before: your tests, your pins, what a seed draws, the files and the command line.

## Platforms

proptastic runs in full on macOS 15 and Linux, and its own tests run there. It builds for iOS 18,
tvOS 18, watchOS 11 and visionOS 2, for tests run in a simulator or on a device, and CI holds it
to that; its own tests don't run there yet. Those systems let an app start no other program, so
there TLC, a Lean or command model, and replaying a crash in a child process each say they can't
when asked, and a crash is reported unshrunk. Android builds the same way, with the same parts
left out. WebAssembly isn't supported: WASI has no processes, signals or threads, and proptastic
names a crash by its signal and runs steps on threads.

## Contributing

Issues and pull requests are welcome. `just start-here` says what the repository is and where
things are, the build's commands are [just](https://just.systems) recipes (`just --list`), and
`just check` runs everything a pull request needs to pass. [CONTRIBUTING.md](CONTRIBUTING.md) says
how to report a bug, set up and make a change, and why a warning fails under `just` and not under a
plain `swift test`. [AGENTS.md](AGENTS.md) has the conventions the code is held to, and
[contract/](contract/) pins proptastic's contract, the vocabulary and what a failure prints in a
form a test checks, for every edition. To report a vulnerability, see [SECURITY.md](SECURITY.md).
Everyone taking part agrees to the [Code of Conduct](CODE_OF_CONDUCT.md).

## Licence

[Apache License 2.0](LICENSE).

