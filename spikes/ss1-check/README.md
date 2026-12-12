# SS1 spike: the check, test identity and colour

Spike for the Swift edition plan (vault: `reports/Proptastic Swift edition plan.md`, section 3).
Not proptastic's design: just enough code to answer three questions before the first code PR.
Run on the 5090 (Linux x86_64) in `swift:6.3.3-noble` and `swift:6.2-noble` (6.2.4), 12 Dec 2026:

```sh
docker run --rm -v "$PWD":/w -w /w swift:6.2-noble swift test
```

## 1. How a check learns that a try failed, and quiets every try but the reported one

A failing `#expect` records an issue and carries on, so a library can't learn of it by catching.
Three ways tried, each on a property that fails for a list holding a value of 10 or more:

| Way | What a library does around each try | Failing tries seen | What the test printed |
|---|---|---|---|
| A | `IssueHandlingTrait.compactMapIssues { keep it; return nil }.provideScope(for: Test.current!, testCase: Test.Case.current) { try body(input) }` | Yes: `#expect`, `#require` and a throw | **Only proptastic's report**: `[18, 9, 13, 6]` shrank to `[13]` with no other issue |
| B | `withKnownIssue(isIntermittent: true) { … } matching: { keep it; true }` | Yes | A "recorded a known issue" line for every failing try, and "failed with 5 issues (including 4 known issues)" |
| C | Plain closure, catching only throws | Throws only | 73 issues for one property: every failing try's `#expect`, and no shrink |

**Answer: way A, on 6.2.4 and 6.3.3 alike.** The issue-handling trait's `provideScope` is public
API (`TestScoping`, Swift 6.1; `IssueHandlingTrait`, 6.2), and a library can call it itself around
each try with the running test. Issues recorded inside the scope reach the trait's closure and
are dropped when it returns `nil`; the final report is one `Issue.record(…, sourceLocation:)` at
the property's own line.

Consequences for the library:

- **`check` is `async`** (`provideScope` is): `await forAll(…).check { xs in #expect(…) }` inside
  an `async` test. A synchronous `check` would have to block a cooperative thread on a semaphore,
  which way B's harness did and which risks a deadlock when many tests run at once. To decide in
  SC2: `check` async only, registered as a Swift difference.
- `#expect` and `#require` both work inside `check`: Q11's fallback rule (`try #require` only)
  isn't needed under Swift Testing.
- `#require` both throws and records an issue; the scope drops the issue, the catch sees the
  throw. A failing try is "threw or recorded an issue".

## 2. Identity: what the stream is keyed on

| Test | `Test.current.name` | `Test.current.id` |
|---|---|---|
| `@Test func plain()` | `plain()` | `SwiftTestingTests.Identity/plain()/CheckTests.swift:40:4` |
| `@Test("A display name") func named()` | `named()` (display name separate) | `…/named()/CheckTests.swift:41:4` |
| `@Test(arguments:) func parameterised(value:)` | `parameterised(value:)`, the same for each case | `…/parameterised(value:)/…` |
| `func labelled(amount value: Int)` | `labelled(amount:)` | `…/labelled(amount:)/…` |
| nested suite `Identity.Nested.deeper()` | `deeper()` | `SwiftTestingTests.Identity/Nested/deeper()/…` |

- **Key on `name`:** the function's name with its argument labels, `labelled(amount:)`, which is
  the signature in Swift's own form and leaves out the suite and module (decision 12; mutastic's
  renamed copies draw the same). The id holds the module, suites and source line, so it suits
  the manifest's `id` and `at`, not the stream.
- `Test.Case.current` says which arguments a parameterised case has. Whether each case draws its
  own stream is a contract question (SC2); Java's and Rust's tests have no cases.
- **`Test.current` is a task-local:** `nil` in a `Task.detached` and on another OS thread. Steps on
  threads must take the test from the thread that calls `check` and hand it on.
- **XCTest:** an `XCTestObservation` registered with `XCTestObservationCenter.shared` sees
  `testCaseWillStart`, and the case's `name` is `XCTestCheckTests.testIdentity`, so the key takes
  the part after the dot (on Darwin it reads `-[Class method]`: check on the Mac).

## 3. XCTest

- An observer sees each `XCTAssert…` failure (`testCase(_:didFailWithDescription:…)`), but a library
  can't stop it counting: `recordFailure` (Linux) and `record(_:)` (Darwin) are overridable only by
  the test's own class. So under XCTest every failing try's assertion would be recorded.
  Options for SL23: a `PropertyTestCase` base class that overrides them and routes through
  proptastic's scope; or, under XCTest, a try fails only by throwing (`XCTUnwrap`, `try require`).
- **`#expect` inside an XCTest method is lost on Linux:** on 6.3.3 it printed nothing, the observer
  saw no failure, and the test passed. Inside `check` under XCTest, proptastic must refuse
  `#expect` (no `Test.current`, so it can tell) rather than let it pass silently.

## 4. Colour

The tests' stdout and stderr are never a terminal under `swift test`: SwiftPM pipes them.

| How the tests ran | stdout a tty | `TERM` | `NO_COLOR` |
|---|---|---|---|
| `swift test` on a terminal | no | `xterm` (passed through) | unset |
| `swift test \| cat` | no | `xterm` | **`1`, set by SwiftPM** |
| The test binary directly, no terminal | no | unset | unset |

So `isatty` can't decide colour in Swift. The rule for E5: colour when `NO_COLOR` is unset and
`TERM` is set and isn't `dumb` (with `PROPTASTIC_COLOR` overriding, as in every edition); under
xcodebuild, never.

## Left for the Mac

- Way A under Xcode's toolchain and under `xcodebuild test`.
- XCTest on Darwin: the observer's case name, `record(_:)`, and `#expect` inside an XCTest method
  with Xcode 26's interop.
- Colour under Xcode's console.
