# Working on proptastic-swift

proptastic-swift is property-based testing for Swift, one edition of a library with one
vocabulary across Java, Rust and Swift: `forAll(lists(integers(Int.self)))…check { xs in … }`,
inside a plain `@Test`. proptastic/proptastic's VOCABULARY.md is the vocabulary and the rules
for what a failure prints; its `contract/v1.json`, pinned here in `contract/`, holds the same words,
decisions and registered differences in a form a test can check (`Tests/ContractTests`). This
file is the conventions the code is held to, and why. They're proptastic's and mutastic's, so a
habit learned in one repository holds in the others.

Use `just <verb>`: `just --list` shows them. Run `just check` before a pull request; `just ci` is
what CI runs. Call `swift` directly only when no recipe exists.

## Build

```sh
just setup         # once per clone: the commit message hook
just start-here    # what the repository is, how to try it and where things are
just check         # format and lints, the contract's pin and tests, and the tests
just bench         # time the library's run of a property, scenario by scenario
just fmt           # format the code
just lint          # swift-format and SwiftLint, without the tests
just test --filter SeedTests  # one suite's tests
just coverage      # the tests measured, held to the line-coverage floor (100%)
just probes        # the coverage probes' tests, in a build with sanitizer coverage
just reference     # the API reference, built by DocC with warnings as errors
just pin-contract  # copy proptastic's contract at main (or a commit) and pin it
just docs          # the docs' Swift compiled and run, each capture held to its run
just docs-output   # write the docs' captures and docs/swift.json again
just release-check 1.3.0  # what releasing 1.3.0 needs (RELEASING.md)
```

The library builds with Swift 6.2 and later (Brian, 12 Dec 2026), for macOS 15, iOS 18 and
Linux, and for tvOS 18, watchOS 11, visionOS 2 and Android, which CI's `apple` and `android` jobs
build as the Swift Package Index does. Only macOS and Linux start another program: code that does
(TLC, Lake, models, crash replays) sits under `#if os(macOS) || os(Linux)`, with a plain refusal
in its `#else`, which no test runs, so keep it a line that only refuses.

On Linux without a toolchain, use the image CI runs in:
`docker run --rm -v "$PWD":/w -w /w swift:6.2-noble swift test`. SwiftLint isn't part of the
toolchain: `scripts/swiftlint.sh` fetches the pinned version and checks its checksum.

The Swift proptastic's docs site shows lives in `docs/`, a package of its own that depends on
this one by path: each snippet is code between `// snippet: <name>` and `// end snippet` that its
tests compile and run, and each capture what a property there printed, held exactly
(`docs/output/`). A property that fails on purpose runs only in the child process its capture is
taken in. `docs/swift.json` gathers both, and proptastic pins it (`scripts/pin-swift.sh` there),
so a page never shows Swift that doesn't build and run; the README's Swift blocks and its failure
are held to the same snippets and captures (`docs/Tests/DocsTests/ReadmeTests.swift`). CI runs it
on Linux and on a Mac, as a capture must be the same on both: where one differs, say why in the
pull request, never mask it.

The API reference is DocC's, and every Swift listing in a doc comment, ```` ```swift ````, is an
example the docs package runs: its `DocExamplesPlugin` writes each module's as tests on every
build, never committed, each in a suite named for its file and line, and `just docs` runs them, so
the reference shows only code that compiles and passes. An example stands alone, declaring what it
calls, and runs something: a statement, a `@Test` or an XCTest case. Output is ```` ```text ````.
Every word of the contract's vocabulary has one in the doc comment of a declaration that spells
it, which `WordsTests` holds. The `lean(…)` example follows the docs' Lean counter, which only a
build of `docs/models/lean` runs: `sh scripts/lean-models.sh <folder>` builds it as CI does, and
elsewhere the example is skipped, saying how.

mutastic runs on this code from its first pull request (`.github/workflows/mutants.yml`): each
pull request's changed lines, in six shares, failing on a miss that isn't in
`.mutastic/baseline.yaml`, and two of 32 shares of every mutant each night, each held to the score
floor, so 16 nights run them all. A new miss is fixed with a test; the baseline is never rewritten
to take one in, and accepting an ignore is Brian's call alone.

## Code conventions

Formatting is swift-format's, with the toolchain, configured in `.swift-format`: that is the
spec, not taste. SwiftLint (`.swiftlint.yml`) holds the limits the formatter can't.

1. Every warning fails the build (`treatAllWarnings(as: .error)`, `--strict`). A warning nobody
   acts on hides the next one. Package.swift sets it where `just` exports `PROPTASTIC_STRICT`, so
   a package that depends on proptastic doesn't inherit it: Xcode builds a dependency with
   `-suppress-warnings`, which conflicts with it.
2. One formatter, pinned with the toolchain. Layout is not a conversation.
3. A snippet must stand alone. Code is read without its imports or its file: in a review, a
   chat, an article. Prefer the form that survives being torn out.
4. Limits are set where the code already is, then held. A limit above the code is one you have
   already failed.
5. When something exceeds a limit, split it and name the pieces. Don't raise the bar, and never
   lower a floor (coverage, mutation score) to make a build pass: fix what moved it.
6. A check earns its place by finding something worth fixing.
7. When you reject a rule, write the reason beside the rule. A `// swiftlint:disable:next`
   carries a comment above it saying why the rule is wrong there; blanket disables are refused.
8. Name and structure carefully; let the formatter handle whitespace.
9. Boundaries are asserted in tests, not described in comments.
10. A test that skips when its inputs are missing has checked nothing. Let the everyday task skip;
    make CI run one that fails. A test of a real tool too slow or heavy for every machine, TLC
    (`RealTLCTests`), runs where its variable gives the tool and always in CI, which fails it
    without one; elsewhere it's reported skipped, saying how to give it, and stand-ins cover the
    same code for coverage and mutation. `BoundNamesTests` is the same: it compares each number
    written with the contract's model, a program `scripts/fetch-serve.sh` fetches and
    `contract/serve/SHA256SUMS` pins, given as `PROPTASTIC_TEST_SERVE`. CI on Linux fails it
    without one. Mutation runs turn it `off`: the unit tests hold the same code, far faster.
11. A line should read as a sentence. Name locals for what they hold, in words: no single
    letters but a loop index. A closure's parameters are words too, and in a check they're what
    the failure prints (`xs = [0, 0]`), so name them as the reader should see them.
12. Name what you'd otherwise repeat or imply. A chain of three or more steps inside a bigger
    function becomes a private function named for what it returns.
13. Say what the collection is. `contains` followed by `append` means a `Set`.
14. Name every regex capture, including the ones nothing reads back.
15. One concern per type.
16. Functions fit a screen: 25 lines, a cyclomatic complexity of 10, and 4 parameters, as
    mutastic's Checkstyle holds Java's. Past 4 parameters is a type waiting to be named. The one
    exception will be the fluent vocabulary's draws, written beside the rule when it comes.
17. No force unwraps, force `try` or implicitly unwrapped optionals: say what's optional, and
    what happens when it's missing.
18. Commits follow Conventional Commits and 42/72: `type(scope): subject` in at most 42
    characters, imperative and lower case; a blank line; then a body wrapped at 72 that says why.
    The types are `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `build`, `ci`, `chore` and
    `revert`. `.githooks/commit-msg` checks each message (`just setup` turns it on), and CI checks
    every new commit. A pull request's title becomes its squash merge's subject with " (#N)"
    added, so it keeps to 42 too, and the squash subject to 50 up to #9999 (Brian, 13 Dec 2026).
    Merge with `just merge <number> [body-file]`, never `gh pr merge` by hand.

## proptastic's own rules

- **Clean-room.** No other property-testing library's code is read, copied or run to write
  proptastic. Words and ideas come from VOCABULARY.md and its design notes.
- **One vocabulary.** A public name is the same word in every edition, cased as Swift cases it. A
  name that differs is a registered difference in the contract, with the reason.
- **The failure message is a contract.** mutastic parses it: the counterexample on the line two
  spaces in, the stacked form, the `0x` seed.
- **A seed draws the same inputs.** The random stream is keyed on the test's name with its
  argument labels (`Test.current.name`), never its suite, so mutastic's renamed copies of a test
  draw what the original drew.
- **Escape what can't be seen.** Values, pin lines and events escape control, format and bidi
  characters, so a drawn string can't hide or reorder what a person or an agent reads.
- **The changelog is files until a release.** An entry is `changes/<section>/<slug>.md`, the entry
  exactly as `CHANGELOG.md` will show it ([changes/README.md](changes/README.md)).
- **Brian's alone:** making this repository public, tags and releases (RELEASING.md), rulesets
  and required checks, secrets, and accepting mutant ignores. Main's required checks are written down in
  `scripts/protect-main.sh`; `--check` says whether main still matches it. Rename a required job
  there too, or no pull request can merge.
