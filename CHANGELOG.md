# Changes

What changes from one release of proptastic's Swift edition to the next, written as changes land.
The newest come first. That's the full record: a release's notes on GitHub are a few highlights,
written for it in `release-notes/`.

## Unreleased

What's merged since the last release waits in [`changes/`](changes/), one file for each entry,
until the next release gathers it here.

## 1.4.0 (2027-01-01)

### Additions

- **A stateful test can visit every state of a small model.** `.inEveryState { … }` takes every step
  from every state, in place of random runs, and a pass says so: `passed in every state: 90, the
  furthest 7 steps in`. The first failure takes the fewest steps there are. Say what the next step
  depends on, as a value that can be compared; the test fails if that leaves something out, or if
  there are too many states to visit. `.omnistatewise { … }` is the same by another name (decision
  223).
- **A search of every state can be given more runs.** `.inEveryState { … }.limit(1_000_000)` visits
  a model that 100,000 runs, the limit unless it says, don't cover. The failure that runs out names
  it.
- **A failure no pin or seed can bring back prints a replay token.** Where the input has no source
  form, or came from a saved counterexample, the corpus or a coverage-guided search, a `replay:` line
  holds the input itself: `PROPTASTIC_REPLAY=pt1_50f2b393_1_0_1_z3 swift test --filter …`, or
  `proptastic run --only='…' --replay=pt1_…`, in every edition. It runs that one input, on any
  machine, and is refused if it's from another test or the test's domains have changed. Every
  `property-failed` event for an input has it, as `token`, and `PROPTASTIC_TOKENS=on`, or
  `proptastic run --tokens`, prints it on every one (decision 226).

### Changes

- **Steps written as an enum get tries for each case.** A stateful property makes 500 tries for
  each step it can take, but steps given as values, `steps(Accounts.init, any(Operation.self))`,
  counted as one step however many cases the enum has, so such a test made 1,000 tries where the
  same steps by name made 500 each. Each case its domain picks between now counts: an `@Arbitrary`
  enum's, `oneOf`'s parts, the cases among `elements`. A test of three or more makes more tries, so
  takes longer and can find a failure it missed; `.tries(…)` still wins. An enum whose `Arbitrary`
  is written by hand still counts as one.
- **Stateful tests find bugs that need one step many times over.** Each try picked its steps from
  all of them, so a run of nothing but `put`, long enough to fill a buffer, hardly ever came up. Now
  a quarter of the runs leave some steps out, each kept or not as a coin falls. A buffer that breaks
  at its ninth item, seldom found before, is found from every seed tried; a bug that needs every
  step takes at most a third more tries. A stateful seed draws other runs than it did; saved
  failures, corpus entries and pins replay as before (decision 222).
- **A long search of every state is far faster, and holds far less.** Past 100,000 runs,
  `.inEveryState(…)` has a run walk on to the next step not yet taken, in place of starting another:
  a shop of up to 100 gold, 80,601 states, takes two and a half minutes and 160 MB, where it ran out
  of memory past 9 GB. It visits the same states, and a failure still takes the fewest steps
  (decision 225).
- **A passing property takes a fraction of the time.** In a debug build, as `swift test` makes, 100
  tries of a list of integers take 6 ms in place of 150, a filtered integer 4 ms in place of 137, a
  string 6 ms in place of 50 and an integer 3 ms in place of 11. A pass counted its draws' values
  one by one to see whether `.exhaustively()` could check them all; now the first few say when
  there are too many. A project's other properties no longer slow each one down: with 300, each
  read them all again, 160 ms. The same seed draws the same values.
- **A stateful test writes its steps out only when it fails.** Each step was written as text as it
  was taken, though a passing run shows none: 20,000 random runs take 0.9 seconds, from 1.9.
- **A run of very many random tries holds little memory.** It kept each try's choices, to run ten of
  them again and warn where one goes differently. A run of 200,000 tries of a stateful test held
  148 MB for it. It now keeps fewer than 2,000, spread evenly over the run, and the ten come from
  those, as in Java, Rust and C#. A run of fewer than 2,000 tries is as it was.

### Fixes

- **Large numbers that overflow when added shrink to the smallest pair.** Two `UInt64`s whose sum
  goes past `UInt64.max` could stop at two huge numbers, as shrinking ran out of tries on small
  gains. It now ends at `1, UInt64.max`, whichever seed found it. Such a failure's counterexample
  changes, and so does its id (decision 212).
- **A budget no longer lets a property pass without a try.** Where `PROPTASTIC_BUDGET` ran out
  before the first try, as a short one could on a busy machine, the property passed having checked
  nothing. At least one try now always runs (decision 213).
- **Big numbers shrink to the smallest that fails.** An `Int128` that had to stay under 1,000 could
  stop at a number like `9223372036854774840`, as shrinking ran out of tries stepping down two at a
  time. It now ends at 1,000, whichever seed found it. A value found at an edge also shrinks sooner
  beside other large numbers. Such a failure's counterexample changes, and so does its id
  (decision 215).
- **A failed `#expect` shows its values under Swift 6.4 (Xcode 27).** A report said
  `Expectation failed: paid == total`, as Swift Testing now prints the values apart from it. It
  says `(paid → 0) == (total → 1)` again.
- **An `XCTAssert…` that fails in a property leads with its own message under Swift 6.4.** The
  report started with `Issue recorded`, which Swift Testing now says of each XCTest failure beside
  the failure itself.
- **On Swift 6.4, a failing `#expect` in an XCTest property isn't called lost.** The failure told
  you to use an `XCTAssert…` or a throw, as the test would pass otherwise. From 6.4 it fails, so
  the advice is left out there.
- **Two numbers that start at different minimums shrink to the smallest pair.** One from 1 and one
  from 0 that overflow when added could stop at two huge numbers, as shrinking only moved an amount
  between numbers with the same range. It now also does where both have the same type and the same
  maximum and neither goes below 0. Such a failure's counterexample changes, and so does its id
  (decision 216).
- **A counterexample no longer says `_` for a value where part of it mattered.** An array of
  versions, each made from a major and a minor number by `domain(…)`, could print `[_]` when only
  the minor didn't matter, though `["0.0"]` passes. It prints `["1.0"]` now (decision 217).
- **`fuzz` names an input that never returns.** A check that looped for ever held its search until the
  time ran out, and without `--for` it never ended, with nothing said of the input. Now an input
  that runs for more than a second ends the search: it's written to `fuzz/hang-<hash>` in
  proptastic's directory, and `fuzz` says which property it was and goes on with the others, as on
  Java. Steps on threads and on tasks keep their own 10 seconds.
- **A property that fails with no counterexample is recorded.** One that failed a health check,
  gave up, or never reached a case it had to check wrote no event, so a tool saw nothing, or the
  event of an earlier run. It now writes `property-inconclusive`, with why, how far the tries got
  and the whole message, which `proptastic run` shows as a failed property.
- **A thread failure whose steps never overlapped says why it can still fail.** It ended with `no two
  of the threads' steps overlapped`, which reads as no race at all. It now goes on to say that the
  steps ended otherwise when run again in that order, so they use something outside their state,
  such as what every run shares, a clock, a random number or the thread they run on (decision 219).
- **A counterexample drawn by its type says which part didn't matter.** For an `@Arbitrary` type,
  `any([Line].self)` prints `[Line(quantity: _, gift: true)]` where only `gift` made it fail; it
  printed `quantity: 0`, as if that mattered too. A `domain(…)` already did this. Such a value also
  shrinks as a hand-written one does, so a few counterexamples may change (decision 108).
- **A step is picked as often wherever it's declared.** With more than four steps, a stateful test
  picked the first four more than the rest, so a bug in the steps declared last could take many
  times the tries to find. Each is now as likely as another (decision 222).
- **A crash under `.exhaustively()` replays the value that crashed.** The next run looked for the
  crash among random tries, so it replayed another value, or found no crash at all. A try that no
  seed draws is now kept by its own choices.
- **A pass never suggests `.exhaustively()` where it would refuse.** Its hint, `this draws 40 ways`,
  counted as many ways as there were tries, holding each in memory, so a long run could name more
  than the 100,000 `.exhaustively()` runs. It now counts no further than those.
- **A long run that follows a spec's graph or a model holds little memory.** It kept every try, as
  a run whose steps TLC judges at the end must, though each had been judged as it ran: 121 MB after
  200,000 tries following a spec. Tries on threads were kept too.
- **Date-times and instants shrink past midnight.** A check that fails from part way through a day,
  such as `instants()` saved as 32-bit seconds, which breaks at 2038-01-19T03:14:08Z, stopped
  shrinking at the next midnight, 2038-01-20T00:00:00Z. It now goes on to the earliest time that
  fails, in `dateTimes()`, `instants()`, `.inZones(…)` and `.inSerials(…)`. What a seed draws is
  unchanged, and saved counterexamples and replay tokens bring back the same input.

### Internal

- **Numbers are checked against the contract's own model.** The contract says how a failure writes a
  number at its type's bound, `UInt64.max`, and that rule is now also a program with its promises
  proved. CI draws 10,000 numbers of each of the 12 types, half at the rule's edges, and compares.
- **Scenario C11, `assume` in a step.** The contract's new scenario pins a run whose first step
  assumes and doesn't hold: the step is skipped, the run goes on, and the failure lists the two
  steps taken. The conformance test's masks now take a fact stacked under its key, as a stateful
  failure prints it.
- **`just bench` times a property's run.** It runs the scenarios every edition of proptastic times by
  the same names, each in a process of its own, and prints its first check and the median of those
  after it. `just bench list` picks some, `--release` builds optimised and `--slow` adds those that
  take minutes.

## 1.3.0 (2026-12-24)

### Additions

- **An API reference, built by DocC.** Each library product has a reference built from its doc
  comments, `Proptastic`'s opening on a page in the README's shape, and `.spi.yml` tells the Swift
  Package Index to build and host it for each release once the package is listed there. CI's
  `reference` job builds every product's with warnings as errors, so a link in a doc comment that
  doesn't resolve fails a pull request, and `just reference` builds it locally.
- **The API reference's examples run.** Each Swift listing in a doc comment is now a test the
  docs package writes and runs on every build, so the reference shows only code that compiles and
  passes. The listings that called code they didn't show, an IBAN's check and a path's join among
  them, now declare it, and `ProptasticModels` has an overview page with the `Models` executable.
- **An example for every word.** Each word of the vocabulary now has an example in the doc
  comment of a declaration that spells it, from `forAll` to `bytes`, 104 listings in all, each
  run by the docs package's tests, and a test there fails on a word the contract lists with no
  example. The model examples follow the docs' own: the leap-year rule by `command(…)`, a TLA+
  spec, and a Lean counter, which CI builds with the Lean `docs/models/lean` pins.
- **The API reference reads as DocC readers expect.** `Proptastic`'s landing page now sorts every
  word and type into topics, from writing a property to models and settings, every module has an
  overview page with topics of its own, and the doc comments link the types they name, so the
  Swift Package Index's reference can be read by task rather than as one alphabetical list.
- **An XCTest failure shows the line it failed on.** An `XCTAssert…` says
  `XCTAssertEqual failed: ("1") is not equal to ("2")`, the values but not what was asserted. A
  property's failure under XCTest now leads with the line of your test the assertion is on, read
  from its source, then XCTest's own message:
  `↳ XCTAssertEqual(sort(xs).count, xs.count)   SortXCTests.swift:22`. A statement over several
  lines reads as one, and one too wide for the output is cut with `…`. Under Swift Testing,
  `#expect` shows the expression already, so nothing changes there (decision 191).
- **A counterexample leaves out what didn't matter, and says how draws relate.** After
  shrinking, each field of a struct or a tuple and each element of an array is tried at its
  simplest and drawn afresh; one the failure holds for whatever it is shows as `_`,
  `[_, _, 0]`, `Trade(symbol: _, buy: _, quantity: 2, priceInCents: 0x4000_0000)` (decision 192).
  A draw named with `.named(…)` that equals an earlier one of its type, is one more or one less,
  or is its negation, is said by it, `a = 0, b = a + 1`, where the failure holds whatever the
  earlier one is, and shrinking brings two such draws together where that is smaller
  (decision 193). The pin line keeps every value. `PROPTASTIC_REDRAWS=0` turns the checks off.
- **Bytes as text: `bytes().inBase64()` and `.inHex()`.** Each text is the encoding of the bytes
  drawn, so a counterexample shrinks to the shortest bytes and stays valid. `.urlSafe()` and
  `.unpadded()` write base64 as URLs and JSON Web Tokens do, and `.nonCanonical()` draws what a
  strict decoder must refuse: stray pad bits, wrong padding, a digit too many.
- **Region zones, and the hours their clocks change: `zones()`.** `dateTimes().inZones(zones())`
  draws London, New York, Kathmandu and ten more, and about one try in five lands a second, an hour
  or a day either side of a change of offset, where code that adds hours on the wall clock is
  wrong. A failure names the version of the tz database its zone's rules came from, `tzdb: 2026e`,
  and one saved under another version says so when it fails again.
- **`PROPTASTIC_NUMBERS=decimal` writes every number in decimal.** A failure names a number at its
  type's bound, `UInt64.max`, and writes one near a power of two in hex. To compare a failure with
  another tool's, or with numbers you've written down, ask for decimal: the counterexample reads
  `18446744073709551615` and the pin `18446744073709551615 as UInt64`. The default is `named`, as
  before (decision 206).
- **`recursive(…)` draws values that hold others like them,** such as JSON, folders and expressions.
  Give it a domain for the leaves and a closure that makes a value from its branches:
  `recursive(numbers) { inner in domain(inner, inner, into: Expr.add) }`. Every draw ends, and stays
  small. Where a branch depends on where it is, tell it: `recursive(height) { left, inner in … }`
  draws each branch from `inner(left - 1)`, so a balanced tree comes out balanced. A failure shrinks
  further than the same tree drawn by hand: its shape can change, a level lower or a branch in place
  of another, and the rest of the tree stays as it was (decision 207).
- **A test on threads can follow a model:** `.threads(2).follows { PlainAccount() }`. Steps on
  threads were compared with the same steps taken one at a time on the code, so a step that's wrong
  on one thread as well passed. Give a plain version of the class, with no locks, and what each
  step recorded must also fit some order of the steps on it. Races are found and said as before,
  and a failure that only the model shows says it isn't one (decision 209).

### Changes

- **A failure under a strict filter shrinks to the least value the filter keeps.**
  `integers(Int32.self).filter { $0 % 10 == 0 }` failing over 100 shrank to `110` from 24 of 300
  seeds; it stopped at `150` and the like from some and past 10,000 from 186, as a value the filter
  rejected read to the shrinker as a pass. Once the other passes are stuck, each value a filter drew
  is now lowered by a binary search whose candidates draw the filter's attempt again after them,
  one higher each time, so one run finds the least value at or above a candidate the filter keeps.
  It reaches `110` from all 300, alone or in a list, through the Java edition's candidates (decision
  183). A filter that keeps fewer than one value in a hundred can still stop short. A seed draws
  the same inputs as before, but under a filter the counterexample it shrinks to, its pin line and
  the counterexample it saves can differ.
- **A stateful property makes 500 tries for each step it can take, and at least 1,000.** A bug in
  a stateful test needs a few steps in an order, and 100 tries seldom drew them: the guides' race
  of three orders, 100 tries found from fewer than half of seeds 1 to 20, and the 2,000 its four
  steps now make find it from every one (decision 185, S27). A property that says `.tries(n)`
  and `PROPTASTIC_TRIES` win as before, `nightly` makes ten times the new default,
  steps on threads keep 100, and a property of values keeps 100. What a seed draws is unchanged: a
  stateful property's first 100 tries are the ones it drew before, so every printed rerun line
  still reproduces its failure; the tries after them are new, and a property that calls `target()`
  begins its targeted tries later, a quarter of the way into its new count. A `.follows(spec(…))`
  pass now says it followed the spec on its new count of runs.
- **A draw with no name says which of how many it is, and how to name it.** Where a failure named
  a draw it has no name for by its place, `value 2`, under `fails for any:`, in the `sizes` table
  and in events, it now says `value 2 of 3`, so you needn't count the counterexample's values to
  find it. A failure of two or more draws, one with no name, ends with a line saying how to name
  it: `! value 2 of 3 has no name: name its domain with .named("…")`. A closure's parameter names
  can't be read, so `.named(…)` is how a draw gets one. What a seed draws is unchanged (decision
  187).
- **A number at its type's bound reads as the bound's name.** A whole number at its type's largest
  or least value, or 99 or fewer from it, prints as Swift names it, `UInt64.max`, `Int64.min + 2`,
  on the counterexample line and the pin line alike, where it printed `18446744073709551615`. One
  within one of a power of two from 2^17 prints in hex, its digits in fours: a `UInt64` of 2^32 − 1
  is `0xFFFF_FFFF`, pinned as `0xFFFF_FFFF as UInt64`. A number of five digits or fewer prints as
  before, and an event's `values` keep every number in decimal, a stateful test's steps included.
  The pin line still compiles to the value that failed. What a seed draws is unchanged (decision
  188).
- **`fails for any` tries each draw's simplest value first.** A draw that fails only from some
  threshold up was named by `fails for any` though it mattered: five waits of 0 to 100 ms that must
  add up to less than 9 ms shrank to `[0, 0, 0, 0, 9]` and said `fails for any: waits`, as hardly a
  fresh five adds up to less. Each draw is now tried at its simplest value, five 0s here, before
  it's drawn afresh, so the waits mattered, and the failure prints `waits = [_, _, _, _, 9]`
  (decision 197). It costs one try more for each draw. A seed draws the same inputs and shrinks to
  the same counterexample as before, and its pin line is unchanged; only the `fails for any` fact,
  and the parts it no longer hides, can differ.
- **A search says when the failure it met isn't new.** `proptastic fuzz` adds what it finds to the
  corpus, and the next night's search meets it again until it's fixed. The property's event now says
  `fromCorpus: true` then, a crash's too, so `fuzz` reports a bug you know about as one, and exits
  1 only for a new one (decision 199).
- **Failures shrink further where two things must change at once.** Numbers one apart, `[59, 60]`,
  reach `[10, 9]`; an index into a list drops with the element before it, `[0, 5, 0, 0, 0, 1]` to
  `[1, 0]`; an amount moves from one number to the next; and a tree's branches swap. The public
  [shrinking challenge](https://github.com/jlink/shrinking-challenge)'s eleven failures now end at
  one answer from every seed. Such a failure's counterexample changes, and so does its id
  (decisions 193 and 202).
- **More failures shrink to the smallest, in fewer runs.** Numbers that only have to stay in order,
  such as a search tree's keys, drop to `1`, `2`, `3` in one step, where each went down a notch at a
  time. A number can also go down as a later one goes up, so a failure that needs `b = a + 1` ends at
  `a = 0`, not `a = -1`. A failure near a clock change ends at the same date from almost every
  seed. Such a failure's counterexample changes, and so does its id (decision 203).
- **Failures in nested structures, such as a parser's terms, shrink further.** Deleting one part can
  leave a number after it off by one, such as a variable that counts the scopes around it. Shrinking
  now deletes the part and moves that number by one together, where each alone made the failure go
  away. Such a failure's counterexample changes, and so does its id (decision 204).
- **Two lists or records that depend on each other shrink the same in every edition.** From `[1]` and
  `[2]`, which must stay one apart, Java reached `[0]` and `[1]` where Rust and Swift stopped; for two
  records it could be the other way round. Each now tries both ways. Such a failure's counterexample
  can change, and so its id (decision 193).
- **The `pr` profile makes each property's own tries.** It ran the corpus and then 10 random tries,
  whatever the property said, and 10 is too few: over 278 pairs of a property and a planted bug,
  10 tries found 45% and 100 found 74%. Now it runs every corpus entry and then the property's
  tries: `.tries(…)`, else 100, and 500 a step for a stateful property (decision 208). To keep a
  pull request's run as short as it was, set `PROPTASTIC_TRIES=10`; to hold back only the slow
  properties, set `PROPTASTIC_BUDGET`, `2s` say.

### Fixes

- **A stateful test's pass no longer hints `.exhaustively()`.** Steps over few values, such as one
  step with no arguments, passed with `this draws 51 values: .exhaustively() checks them all`,
  which a stateful test has no `.exhaustively()` to take; it says nothing, as Java's does.
- **proptastic builds for iOS, tvOS, watchOS, visionOS and Android.** 1.2.1 declared iOS 18 but
  built only for macOS and Linux, as starting TLC needs Foundation's `Process`, which no other
  system has. Starting TLC, Lake, a model's program or a crash replay's child is now built only on
  macOS and Linux; elsewhere each says plainly that it can't, and the rest of the library is the
  same. tvOS 18, watchOS 11 and visionOS 2 are declared beside macOS 15 and iOS 18. WebAssembly
  isn't supported.
- **An email at a long host stays within 254 characters.** `emails(_:)` kept one character of local
  part however long the host, so at a host of 253 characters, which `domains(_:)` and a test's own
  hosts can give, it drew an email of 255. Such a host now loses its leading labels, as
  `domains(_:)` drops them, until one local character fits (decision 194). It draws nothing
  more: a seed draws the same choices, and only an email at such a host is drawn differently, at a
  shorter host under the same domain.
- **A chain split over lines shows from its start.** A failure under XCTest in a helper method
  called at the end of a chain split over lines showed only that call on its line,
  `↳ .located()`. It now shows the chain from its receiver,
  `↳ fee.map { fee in fee + 1 }.located()`.
- **A pin line builds an optional holding nil.** A failing input with an optional that held an
  optional's nil, an `Int??` of `.some(nil)`, was pinned as `Optional(nil)`, which Swift builds as
  `nil`, so the pinned run tried another input. It's written `.some(nil)` now, as is any optional
  holding an optional.
- **A finite `Double` or `Float` prints as Java prints it.** A counterexample, `fails for any` and
  an event's text wrote Swift's own `description`, `1e-05`, `0.0001` and `10000000.0`, where every
  other edition writes `1.0E-5`, `1.0E-4` and `1.0E7`, and the least double as `5e-324`, not
  `4.9E-324`. They now write what JDK 19 and later's `Double.toString` and `Float.toString`
  specify (decision 195). The pin line keeps Swift's literals, and a seed draws what it drew.
- **The `.exhaustively()` hint counts ways, not values.** A random pass over few enough draws
  hinted `this draws 258 values: .exhaustively() checks them all` for `oneOf` a byte or one of its
  ends, though a byte has 256 values: it counts the choice sequences `.exhaustively()` would run,
  and two can draw one value. It now says `this draws 258 ways`, `1 way` for one (decision 196).
- **A pin of a subnormal number compiles without a warning.** A failing `Float` under about 1.2e-38
  was pinned as `1e-45 as Float`, a literal swiftc warns "underflows and loses precision", so the
  pin didn't build where warnings are errors. A `Double` under about 2.2e-308 did the same on Intel.
  They're written `Float("1e-45")!` and `Double("5e-324")!` now, the same numbers read from their
  text.
- **A pass of every value counts ways, as the hint does.** `.exhaustively()` printed
  `passed every value, all 258` for `oneOf` a byte or one of its ends, though a byte has 256
  values: it counts the choice sequences it ran, and two can draw one value. It now says
  `passed all 258 ways it draws`, `the 1 way it draws` for one (decision 198).
- **A step given an empty `Dictionary` follows a TLA+ spec.** TLC prints an empty function as
  `<<>>`, as it prints an empty sequence, so an empty dictionary never matched the function in the
  spec's `last`. It does now.

### Internal

- **A release's GitHub notes are written for the reader.** They were its section of CHANGELOG.md,
  every change in the words of someone working on proptastic. Each release now publishes
  `release-notes/X.Y.Z.md` instead, a few highlights written in the release commit, benefit first
  and with no pull request or decision numbers, then a link to the changelog's section.
  `scripts/changelog.sh notes` fails without them, and `just release-check` says they're missing;
  RELEASING.md's "Release notes" says how to write them.
- **The API reference says what was decided, not which decision.** It cited proptastic's contract by
  number, "(decision 120)", which no reader could look up. `just reference` now
  refuses one.

## 1.2.1 (2026-12-18)

### Fixes

- **A package that depends on swift-syntax itself can depend on proptastic too.** proptastic
  required swift-syntax 602.0.0 exactly, for its macros, so SwiftPM refused a package that needed
  another version as well, such as one with macros of its own on 600 or 601. It now takes any
  swift-syntax from 600.0.0 up to, not including, 605.0.0, and CI builds the package and tests the
  macros at both ends of that range, on Swift 6.2, 6.3 and a Mac.

## 1.2.0 (2026-12-17)

The Swift edition's first release, numbered as the train whose features it ships: what the Java
and Rust editions' 1.2.0 have, to proptastic's contract, but `zones()`, `bytes().inBase64()`,
`.inHex()` and `.nonCanonical()`, which come in 1.3.0. From 1.3.0 the three editions release
together.

### Additions

- **A property in Swift: `forAll(…)…check { … }`.** Inside a Swift Testing `@Test`, `await
  forAll(digits).example(7).tries(50).check { digit in #expect(…) }` checks the pinned examples,
  then random tries drawn from a seed keyed on the test's name, and reports the first failing input
  once, at the property's line, with the seed. A try fails by throwing or by recording an issue,
  and `try assume(…)` skips one. Shrinking and the full report come next.
- **`integers()` of every width, and `booleans()`.** `integers()` draws an `Int`, and
  `integers(UInt8.self)` any standard integer type up to `Int128` and `UInt128`, bounded by
  `.atLeast`, `.atMost`, `.greaterThan` and `.lessThan`, with `.excluding(0)` stepping over the
  values it leaves out. A choice of 0 is 0 or the bound nearest it; at random both ends come up
  often, and so do the widths where narrowing and overflow break, 127 and 128 on up. A domain
  with no values, `integers().atLeast(10).atMost(1)`, fails its test saying why and how to fix it.
- **`doubles()` and `floats()`.** A try draws a whole number first, then one with sixteenths,
  then anything in range, so a counterexample shrinks to the plainest number that fails. Unbounded,
  they also draw NaN, the infinities, -0.0 and the smallest subnormal; `.finite()` and any bound
  (`.atLeast`, `.atMost`, `.greaterThan`, `.lessThan`) leave those out. One try in 16 draws one of
  the edges in range where money, rounding and printing break, such as 0.1, 4.35 and 2^53.
- **`elements`, `oneOf`, `weighted`, `.map`, `.filter`, `.flatMap` and `domain(…)`.** Pick one of
  some values, `elements("buy", "sell")`, or of some domains, `oneOf(deposits, withdrawals)`, each
  as likely unless `weighted(3, …)`; pass values through `.map`, keep some with `.filter`, or let
  one value pick the next domain with `.flatMap`. Build your own with `domain { source in … }`,
  or from others with `domain(symbols, quantities, into: Trade.init)`. A filter that finds nothing
  in 100 draws discards the try, and giving up names it: `a filter rejected 100% of them`.
- **`lists`, `sets`, `maps` and `optionals`.** Swift's `Array`, `Set`, `Dictionary` and
  `Optional`, smallest first, so a counterexample shrinks by dropping elements. Size one with
  `.ofSize(3)`, `.ofSize(atMost: 50)` or `.ofSize(atLeast: 1, atMost: 50)`, `.nonEmpty()` or
  `.averageSize(20)`; unsized, a collection holds up to 100 elements, about 7 on average. A set or
  map that can't reach its least size from its elements discards the try.
- **`bytes()`, `.edges(…)` and `.excluding(…)` on every domain.** `bytes()` draws `[UInt8]`, and
  one try in 8 an edge: empty, all zero, all 0xFF, or the invalid UTF-8 a decoder must refuse.
  `.edges(1900, 2000, 2100)` adds edge values of your own, drawn one try in 8. `.excluding(…)`
  leaves values out of any domain: whole numbers and `elements` step over them, so none is drawn;
  any other domain rejects one as a filter does.
- **Ranges where a domain or a size goes.** `forAll(1...6, 0.0..<1.0)`, `lists(0..<10)` and
  `.ofSize(1...50)` take a range with its Swift meaning, for every standard integer type,
  `Double` and `Float`. A range is still a plain sequence, so `(1...6).map { … }` keeps its
  meaning in a test file that uses proptastic. A range that holds nothing, `3..<3`, fails its test
  as written, with the range to write in its place.
- **A property leaves its files: the manifest, its event, its counterexample and its corpus.** Each
  `check` records its line in `properties.json` once its examples pass, writes its last event to
  `events/`, saves the counterexample it found and replays it first next time, deleting it once it
  passes, and runs its corpus's entries among its tries. They go in `.build/proptastic` and
  `.proptastic/corpus` in the package's root, found from the `forAll(…)`'s source file, never the
  process's directory, and test processes take turns on the manifest under a file lock.
  `PROPTASTIC_DIR`, `PROPTASTIC_EVENTS`, `PROPTASTIC_REPLAY`, `PROPTASTIC_CORPUS` and
  `PROPTASTIC_CORPUS_RECORD` say where, and which.
- **`dates()`, with `.excluding(.saturday, .sunday)` and `.on(…)`.** Foundation has no civil
  date, so a date is a `Date` at midnight UTC, from 1900 to 2100 unless bounded, about one try in
  five a calendar edge: a leap day, a month end, the ISO week-year's seam, a quarter end, and the
  days a business calendar turns on. `.excluding` takes weekdays, dates or a function, and is
  drawn by index, never filtered; a failure shrinks toward Monday 1 January 2001.
- **`times()`, `dateTimes()`, `instants()`, `durations()` and `offsets()`, with `.every(…)`.**
  A time of day is a `Date` on 1 January 2001 in UTC, a date-time or an instant a `Date` drawn as
  a day with its calendar edges and then a time, a length Swift's signed `Duration`, and an offset
  a `TimeZone` of whole minutes within 18 hours. Each draws its edges about one try in five, and
  `.every(.seconds(900))` keeps times on a grid from midnight.
- **`decimals()` and `uuids()`.** `decimals()` draws Foundation's `Decimal` as its places, up to
  `.places(n)`'s most, then a 64-bit unscaled value, so a failure shrinks toward fewer places,
  then toward zero; about one try in five it's a tie, zero at the most places or the value's digits
  moved, as decision 158 lists. `uuids()` draws `UUID`s of version 4 and 7, their version and
  variant set by construction, and the nil and max UUIDs as edges.
- **Each draw records where it starts and ends, and an edge its plain form** (decisions 80 and
  108), as the shrinker needs: a list's span holds its elements', from each one's flag, a map's
  its entries', a record's its fields', and a filter's each value it drew. Only a replay the
  shrinker asks for keeps them, so a random try draws as fast as before.
- **A failure shrinks to the smallest input that fails the same way.** The shrinker is Java's
  and Rust's, pass for pass, so a failure shrinks through the same candidates to the same
  choices in every edition (decision 176): it deletes, gathers, zeroes, sorts and lowers whole
  elements, entries and fields by the spans each draw records (decision 108), and an edge
  shrinks as the plain value it is (decision 80). A smaller input that fails another way, a
  thrown error of another type or an issue of another shape and place, is another bug and is
  never kept (E29). A failing input is run again first: one that passes is reported as flaky,
  `counterexample:` with a `! flaky:` line, and isn't shrunk. `PROPTASTIC_SHRINK=false` reports
  it as found.
- **A failure's report: its facts aligned, a line to run it again, colour, and escapes.** Under
  the header, `shrunk counterexample:` and the facts after it align on the colon; past the width
  (`COLUMNS`, else 100) or with a value on several lines they stack, and a wide value breaks as
  `swift format` breaks a call. `rerun:` runs that one test again from its seed, `swift test
  --filter 'Module.Suite/test\('` under SwiftPM, or `xcodebuild test … -only-testing:` with
  `TEST_RUNNER_` settings, keeping the tries, profile, certainty and incomplete the run was set
  to; `PROPTASTIC_COMMANDS=proptastic` makes it the CLI's. `PROPTASTIC_COLOR` takes `auto`,
  `always` or `never`; `auto` colours when `TERM` is set and isn't `dumb` and `NO_COLOR` isn't
  set, and `FORCE_COLOR` forces it. A drawn string is quoted, and the characters Unicode 16.0
  calls controls, format, private-use, unassigned or separators are written `\u{202e}`, in values
  and in events alike.
- **`any(T.self)`, behind the `Arbitrary` protocol, and `.with` by key path.** Draw a value by its
  type: `any(UInt8.self)`, `any([Set<Int32>].self)`, `any(Trade.self)`. Every integer and
  floating-point type, `Bool`, `Optional`, `Array`, `Set` and `Dictionary` is drawn as its word
  draws it, and a type of your own conforms by drawing from the `Source`. Give one field a domain
  of its own wherever its type is drawn, however deep, by its key path:
  `any(Order.self).with(\Line.quantity, integers(UInt32.self).atLeast(1))`. A type that holds
  itself, through an enum's case, an `Optional` or a collection, draws only what ends it past 4
  levels deep, so every draw ends.
- **`@Arbitrary`, from `ProptasticMacros`.** Mark a struct or an enum `@Arbitrary` and
  `any(T.self)` draws it: a struct field by field in the order declared, through its memberwise
  initializer, each stored property by its key path, so `.with(\Trade.quantity, …)` reaches it; an
  enum as one of its cases in the order declared, the first the simplest, each associated value by
  its type. An `indirect` enum that holds itself picks only the cases that end it past 4 levels
  deep. The macros are a product of their own, so a package that uses only `Proptastic` never
  builds swift-syntax; `import ProptasticMacros` brings `Proptastic` with it.
- **Coverage probes, for the coverage-guided search to come.** Tests built with sanitizer
  coverage (`-Xfrontend -sanitize=fuzzer -Xfrontend
  -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp`) count each edge of their
  code and keep what it compares with, through one small C target, proptastic's only unsafe code.
  Only the modules covered count, never proptastic's own, told apart by each function's mangled
  name in the test binary's symbol table, ELF or Mach-O. A build without the flags calls none of
  it and pays nothing.
- **Strings, their alphabets and numerals.** `strings()` draws a `String` a Unicode scalar at a
  time in strings' order, `a` the simplest, leaning to the edge characters, formula triggers and
  whole grapheme clusters one character in four, with `ofLength`, `nonEmpty()`,
  `averageLength(_:)`, `from(…)`, `nonBlank()` and `singleLine()`. A length counts scalars, as
  `unicodeScalars` does, not `count`'s grapheme clusters (E17). The named alphabets are `String`'s
  static members, `strings().from(.letters, .digits)` (E27). `numerals()` draws text that looks
  like a number, for code that parses one.
- **A failure's pin line, draw names, `.writtenAs(…)` and a stable order for sets and
  dictionaries.** After the counterexample, `pin it:` gives the line that keeps it as an example,
  in Swift's own literals so it compiles where it's pasted: `.example([0, 0])`, `50 as Int64`,
  `Int64.min`, `Double.nan`, `Set([1, 2])`, `Optional(5)`, `Order(held: 0)`, `.buy`, and bytes in
  hex, `[0xCA, 0xFE] as [UInt8]`, as the counterexample line now shows them too. A value Swift
  can't write pins the seed instead, `.seed(0x…)  // no source form for this input`, unless its
  domain says how with `.writtenAs { money in "Money(cents: \(money.cents))" }`. `.named("low")`
  names a draw, `low = 1` on the counterexample line and `/* low */` before its value in a pin of
  several, since a closure's parameter names can't be read at run time. A set's items and a
  dictionary's entries are shown and pinned in a stable order, by how each is shown, runs of
  digits by their value, and infinities and not-a-number print `Infinity`, `-Infinity` and `NaN`.
- **Strings a regex matches.** `strings().matching(#"[A-Z]{3}-\d{4}"#)` draws strings a regular
  expression in Swift's `Regex` syntax matches in full, read by proptastic's own parser and each
  draw checked with `wholeMatch` a Unicode scalar at a time (E16). Each alternative is as likely as
  another, a repeat is its least and about 7 more, and a character is the simplest its class holds
  first, so a counterexample shrinks to `"AAA-0000"`. A part that draws no character, a
  lookaround, a back reference, a boundary, a flag or a Unicode property, is refused by name.
- **A try that traps is named, then shrunk in child processes.** An index out of range, a force
  unwrap of `nil` or a failed `precondition` ends the test process, as Swift can't unwind it:
  proptastic now says which property crashed, its seed and the line to run it again, before Swift's
  own crash report. The next run of that test replays the crashing try in child processes, each the
  test binary run for that one test, shrinks it there to the smallest input that traps at the same
  place, and reports it as any failure, saying how many child processes it took. Tests running
  beside the crash don't finish, and aren't replayed. `PROPTASTIC_REPLAY=false` turns it off.
- **A string shrinks to everyday characters.** A counterexample with fewer characters past
  printable ASCII is simpler, before it has fewer choices (decision 43), so a failure on a string's
  length shrinks to `"aaaa"`, never `"aa😀😀"`. A string records its characters' spans, so the
  shrinker deletes and sorts whole characters: the contract's shrink traces that draw strings are
  held too.
- **A failure reads as it does in Java and Rust.** The contract's conformance scenarios, C1 to C7,
  are Swift properties in the contract tests: a list that repeats an element, an integer past a
  bound, a string too long, a boolean, a failing pinned example, a sum too big and an infinite
  double each report, once the contract's masks are applied, what every edition reports, line for
  line. The contract tests also refuse each of the choices texts the contract refuses, draw what
  its golden ids' choices say, and hold the calendar's window and the whole-number scalars' edges
  to it.
- **Stateful tests: `steps { … }`, `.step`, `.when` and `.invariant`.** `forAll(steps).check()`
  takes the steps each try draws, at most 50, on a new state from `steps { … }`, each `.step` a
  name, a domain for each of none to six arguments and a closure over the state as `inout`; a
  step whose `.when` doesn't hold, or that skips itself with `try assume(…)`, is skipped. Every
  invariant is checked at the start and after each step. A failure leads with `invariant "never
  in debt" broke after step 1: spend(1)`, or with a step's own failure and `step 1 failed:
  spend(1)` under it, `threw` for a step that threw, named by the error's type and its
  `description`; then `shrunk steps:` numbered, the state after the last when it's
  `CustomStringConvertible` or `CustomDebugStringConvertible`, and `pin it:`
  `.example(step("spend", 1 as Int64))`. A broken invariant is keyed on its name, so shrinking
  never trades it for another.
- **Properties run under XCTest as well as Swift Testing.** In an `async` test method, `forAll`
  keys its stream on the method, `testSortKeepsSize`, and records its one failure on the running
  case at the line of `forAll(…)`. A class that inherits `PropertyTestCase` fails a try on a
  failing `XCTAssert…` and keeps every other try's failures from XCTest; in any class a throw
  fails a try, and an `#expect` or `#require`, which XCTest would never see, fails it saying to
  use an `XCTAssert…` or a throw. The rerun line runs the one method again,
  `swift test --filter '<Module>.<Class>/<method>$'`, or under `xcodebuild` with
  `-only-testing:<Target>/<Class>/<method>`. `check` no longer takes a `sourceLocation:`, so a
  file that uses XCTest alone needn't import Testing.
- **`luhnNumbers()`, `ibans()`, `isins()` and `isbns()`, in the `ProptasticIdentifiers` product.**
  Each draws a body by construction, then the check computed from it, so every value passes its
  check, as does every value a failure shrinks to (decision 98). `.mistyped()` draws each a
  character off, a digit for another digit or a letter for another letter, which its check
  catches: both sides of a validator.
- **`.inSerials(…)` on `dates()` and `dateTimes()`, in the `ProptasticSerials` product.** Each
  date or date-time drawn as its spreadsheet serial number, a `Double`, in Excel 1900, Excel 1904
  or OLE Automation (`Serial`, decision 85), so the calendar's edges and refinements carry over
  and a counterexample shrinks with its date. The serials no real date gives, Excel 1900's
  fictitious 60 among them, and the times whose fraction is an edge are drawn as edges too.
- **`paths()` and `paths(.windows)`, in the `ProptasticPaths` product.** Path text, a `String`,
  under a `PathProfile`, `.posix`, `.windows` or `.portable` (decision 120): one to five ordinary
  names and, one in four, a hostile one that broke a real tool, `..`, `.Git`, `git~1`, `CON.txt`,
  a trailing dot, NFD, the other separator or a name past 255 characters. A failure shrinks toward
  `a`. Provisional: which system's rules count is contested.
- **`ipAddresses()`, `domains()`, `emails()` and `urls()`, in the `ProptasticInternet` product.**
  Each drawn by construction in the profile its word names (decision 94): IP addresses as their
  text, version 4 first, shrinking to `0.0.0.0`; RFC 1123 host names, shrinking to `a.com`;
  emails RFC 5322's dot-atom and HTML both accept, shrinking to `a@a.com`; and `https` and `http`
  URLs a WHATWG parser leaves as they are, shrinking to `https://a.com/`. `domains(_:)`,
  `emails(_:)` and `urls(_:)` take the test's own top-level domains or hosts. Provisional.
- **`@StepBuilder`, typed steps and typed pins from a protocol of steps.** Mark a protocol
  `@StepBuilder` (in the `ProptasticMacros` product) and beside `protocol Banking` you get
  `BankingSteps`, a typed method per method of the protocol that takes a domain per argument and
  calls that method on the state, `BankingSteps.steps { Bank() }.deposit(to: people(), amount:
  amounts())`, and `BankingStep`, whose static functions pin each step:
  `.example(BankingStep.deposit(to: "alice", amount: 1))`. A failure of typed steps pins them as
  `BankingStep`'s calls, with no note, so a renamed step breaks its pins at compile time; a pin by
  name, `step("deposit", …)`, replays the same run. A method that can't be a step is a compile
  error at its name saying why: overloaded, generic, `async`, past six arguments, named `steps`,
  `step`, `when` or `invariant`, or taking an argument that's variadic, `inout` or names `Self`.
- **A coverage-guided search inside `check`, for `proptastic fuzz` to arm.** With
  `PROPTASTIC_FUZZ` naming a property, in tests built with sanitizer coverage, its `check` runs its
  examples and saved counterexample as ever, then searches in place of its random tries: from the
  inputs its last search kept and its corpus, until `PROPTASTIC_BUDGET` runs out, the tries
  `PROPTASTIC_TRIES` gives are made, a `STOP` line comes on stdin, or an input fails. A failure is
  shrunk and saved as any other, its header `failed after 859 tries of a search`; a search that
  finds nothing claims no pass. It says how it goes on stdout in protocol 1's answers, and keeps
  what it reached in `.proptastic/fuzz/`, at most `PROPTASTIC_FUZZ_KEEP` inputs a property.
  `PROPTASTIC_FUZZ_COVER` names the modules whose branches count, by default the test's own and
  the one it tests. A binary without coverage says `NOT-READY` and runs its tries.
- **A step's argument can be a value an earlier step kept, or drawn from the state.** `let
  accounts = handles("account", of: Account.self)`; inside a step, `accounts.keep(bank.open())`
  keeps one and `accounts.drop(account)` is done with one; in an argument's place,
  `.step("deposit", accounts, amounts()) { … }` draws one the run kept and hasn't dropped, the
  first kept the simplest, and skips the step while none is. A failure shows `let account1 =
  open()` then `deposit(account1, 5)`, and pins `step("deposit", handle("account", 1), 5 as
  Int64)`. `fromState { (purse: Purse) in integers(Int64.self).atLeast(1).atMost(purse.cents) }`
  draws from the domain the state gives once the step's `.when` holds, so every value drawn is
  one the step can take. Steps that take either are drawn as the try plays them, each taken once
  on the one state the try made; steps that take neither draw as before.
- **A model's JSON, through `Codable`.** The values a property sends a model and the answer it
  checks are written by proptastic's own JSON over `Encodable`, the same as every edition writes
  them: every `FixedWidthInteger` up to `Int128` and `UInt128` an exact whole number, `Float` and
  `Double` floating point, a struct an object of its fields with a `nil` field `null`, an enum's
  case tagged with its name, `{"deposit": {"amount": 5}}`, or its name alone when it holds
  nothing. A `Set` is a set, so a model's array is compared with it in any order, and a
  `Dictionary` an object whatever its keys, a number's in decimal and an enum's by name.
- **Following a model: `.follows(model) { … }`, `lean(…)` and `command(…)`.** In place of
  `.check`, each try's values go to a model, a process of its own speaking JSON lines, and the
  code's answer must be the one it gives, compared as JSON: `model LeapYear said false, code said
  true (outcome common)`, shrunk as any failure. `command("python3", "models/desk.py")` runs any
  executable from the package's root; `lean("TradingDesk")` the program Lake built in
  `models/lean`, `trading-desk`, or `lean(project, executable)`, with `PROPTASTIC_MODELS` moving
  the directory, and fails, naming how to build it, when it isn't built. A pass prints `followed
  model LeapYear 1.2.0 on 100 tries (command; proved leap_iff) · outcomes leap 26 · common 74`
  and how sure it is, and fails when an outcome never came up, unless `.unreachable(outcome,
  reason)` says why it can't, which fails in turn if it does.
- **Steps on threads: `forAll(steps).threads(n)`, `thread([…])` and `first([…])`.** On steps over
  a state that's a `Sendable` class, `.threads(n)`, 1 to 8, draws some steps to take first, on one
  thread, then each thread's, 2 on average and at most 5 each, and runs them on every schedule
  with at most 2 preemptions, fewest first, up to 1,000 a try: only one thread runs at a time, on
  threads of proptastic's own, switching only before each step but a thread's first. A schedule
  fails on a thread that doesn't come back in 10 seconds, named and left running; on a step's
  own failure, `step 2 of thread 2 failed: withdraw(60)`; and on an invariant broken after the
  threads' steps or the first steps. A failure shows `shrunk steps:` as a column per thread, time
  going down, how each step ended under it (`→ threw …`, `→ skipped`), and pins
  `.example(first([…]), thread([…]), thread([…]))`, which runs on every schedule too. Shrinking
  keeps the failure it was given: a stuck thread, a broken invariant by its name, or a step's own.
- **`record(…)`: what a step on threads saw, which some order of the steps must give.** A step
  that records a value, `record(account.withdraw(60))`, has its answer under it in the
  interleaving, `→ true`, and each schedule's steps must fit some order that keeps real time,
  taken one at a time on a new state after the same first steps, every step ending as it did on
  its thread and every invariant holding (Wing and Gong's search). Otherwise the failure leads
  with `no order of the threads' steps, one at a time, gives what they saw`, then what each thread
  saw, the orders tried and where each stopped fitting, the furthest four and how many more, and
  which steps overlapped. A schedule whose steps ran as another's did isn't searched again.
- **Steps on threads compare the state they leave when it's `Equatable`.** The state the threads
  left must equal, by its `==`, the state some order of the steps, one at a time, leaves, so a
  lost update is found even in steps that record nothing: the failure says `and the state ends
  as …` and `the threads left: …`, each by the state's `description`. The search keeps the states
  it has searched from, by the steps done and the state's hash where it's `Hashable`, else by its
  `==`, and doesn't search from one twice. A state that isn't `Equatable` isn't compared or
  cached.
- **A shrunk failure says which values didn't matter.** After shrinking, each draw is drawn afresh
  20 times with the others held, and one that fails as the counterexample did whatever its value
  is named in a `fails for any:` fact between the counterexample and `pin it`, and in the event's
  `failsForAny`. `PROPTASTIC_REDRAWS` sets how many times, and `0` turns the check off.
- **`.exhaustively()` runs every value of small draws, once each.** In place of random tries,
  after any corpus entries, each value runs simplest first, found by counting through the choices
  that draw it (decision 47); a pass says `passed every value, all <n>`. Draws with more than
  100,000 values are refused, naming the most. A random pass whose draws have no more values than
  it tried says how to check them all.
- **`target(score)` climbs toward a failure at the far end of what you can measure.** Inside a
  check, `target(total)`, or `target(count, "items")` for one of several labels, scores the try;
  from a quarter of the way in, each try starts from a label's best, joined to another good one
  or with a few choices changed, and a change that helped goes further (decisions 62 and 177). The
  steps come from Java's own stream, so a seed climbs as it does in Java and Rust. A pass's event
  records each label's best in `targets`.
- **`checkEquals()` and `checkOrdering(…)` check equality's and an order's laws.** They end a
  one-draw chain, as `check` does, and draw three values, `a`, `b` and `c`: `b` again from `a`'s
  choices one try in 4 and near it one in 4, `c` from `b` the same way, so equal and nearly equal
  values meet (decisions 150, 151, 171 and 172). `checkEquals()` checks `reflexive`, `symmetric`,
  `transitive` and `hash`; `checkOrdering(_:)` takes a `SortComparator`, and `checkOrdering()`
  the values' own order, and checks `reflexive`, `antisymmetric` and `transitive`, warning on
  stderr where the order disagrees with `==`. A failure pins as `.example(a, b, c)`.
- **A law's near draw takes a neighbour of its own from strings, doubles and floats.** Where the
  hint asks, `strings()` swaps one letter's case by the contract's table of simple case pairs,
  Unicode 16.0.0, never the toolchain's own case data, and only to a letter the domain draws;
  `doubles()` and `floats()` take the next number either way or one 2^k away, k from -60 to 60,
  held to their bounds (decision 171). So `checkEquals()` finds an address equal ignoring case
  but hashed as written, and two doubles a hair apart that hash apart.
- **`.via("…")` says where an example came from.** After `.example(…)`, on any property, steps or
  steps on threads: a failing example's header ends ` (via "…")`, the text quoted with what can't
  be seen escaped, and a `.via` before any example is refused when the property runs.
- **`@Handle` in a `@StepBuilder` protocol.** Mark a method `@Handle("account")` and its step
  keeps what it returns, shown `let account1 = open()`; mark it `@Handle("account", on: "from",
  "to")` and the parameters it lists are drawn from the handles, so its typed method takes no
  domain for them: `.transfer(amount: amounts())`. A method that keeps and draws carries both.
  `BankingStep` gets a reference per name, `BankingStep.account(1)`, and a typed pin takes it where
  a step drew a handle: `BankingStep.transfer(from: BankingStep.account(1), to:
  BankingStep.account(2), amount: 1 as Int64)`, which replays as the pin by name does. A name that
  isn't a word a number can follow, is a keyword, is a step's too or holds two types, a parameter
  `on:` lists that the method hasn't, and `@Handle` outside a `@StepBuilder` protocol's method are
  compile errors. The typed methods now take any `Argument` in each place, as `.step` does. Swift
  takes no attribute on a protocol requirement's parameter, so the mark lists the parameters on
  the method, where Java marks the parameter.
- **`PROPTASTIC_BUDGET` bounds a run's tries.** Before each try, a run past its budget stops, and
  the property is judged on the tries it made: a pass then says `proptastic: <test> passed 40 of
  1,000 tries before its budget of 2s ran out` on standard error, and its event's `budget` is the
  budget as said, as the manifest's is (decision 131). Stateful tests and steps on threads stop
  the same way. Before, only a coverage-guided search read the budget, so the CLI's rounds ran
  every try they asked for.
- **TLA+ values, and `TLAValue`.** The values a stateful test gives a TLA+ spec for its state's
  variables are written through `Codable`, as a model's JSON writes them, without an enum's tag,
  and compared by the spec's own value: a set with an array holding the same members once each, in
  any order; a sequence with an array, in order; a function or a record with an object, by its
  keys' text; a number with a whole number; a string, or a model value, with a string. A step's
  arguments match a spec's `last` only of their own kind, so `"1"` is never `1`. A type of your own
  conforms to `TLAValue` to say its value itself, as TLC prints one.
- **`.follows(spec(…))`: a stateful test follows a TLA+ spec.** In place of `.check()`, each step
  the code takes must reach a state the spec's step for that action and those arguments reaches,
  read from the graph TLC dumped, `models/tla/<name>.dot`, and a step that changes nothing passes
  only where the spec has no such step. A failure shrinks as any does and says `step N is not one
  spec <name> allows`, what the spec allowed, what the code did, and what differs. A pass names the
  spec with its version, the states and edges reached, each action's steps and the share that left
  the model, and fails when an action never came up unless `.unreachable(action, reason)` says why.
- **A step a spec doesn't allow says which of its invariants the code broke.** Where the spec's
  config names `INVARIANT`s, the failure ends with which of them the code's state keeps and breaks,
  `breaks  invariant Within: position <= Limit, with position = 110, Limit = 100`, then
  `keeps   invariants Accounted`. TLC evaluates them, once, for the failure shown: set
  `PROPTASTIC_TLC` to TLA+'s `tla2tools.jar`, run with `java` from `JAVA_HOME`, else the `PATH`.
  Without it, the line says they weren't checked and why.
- **`Followed`, in Swift: the module a spec's graph is dumped from.** A stateful test follows a
  spec's graph by the history variable `last`, which records each step's action and arguments, and
  the spec's author needn't write it: `Followed` writes a module that extends the spec, declares
  `last`, and checks its `INIT` and `NEXT` with each action recording itself, and the module TLC
  dumps the graph from, which stops past 10,000 states. A `Next` must be actions joined by `\/`,
  each perhaps under `\E`; any other shape is refused, saying where.
- **`Models.build()` and `Models.check()`: the models the tests follow, built before them.**
  `build()` writes each spec's state graph beside it, `models/tla/<M>.dot`, from the module
  proptastic's `Followed` writes, which adds the history variable `last` a stateful test needs, and
  runs `lake build` in `models/lean`; a spec past 10,000 states gets no graph. Run it from an
  executable of the package's own, `swift run Models`, before the tests: `.executableTarget(name:
  "Models", dependencies: [.product(name: "ProptasticModels", package: "proptastic")])`, its
  `main.swift` `try Models.build()` in a `do`, its `catch` printing the error to standard error and
  calling `exit(1)`. Call `check()` from a test, so `swift test` fails while a graph there isn't
  the one TLC dumps from its spec.
- **`any(Character.self)` draws a `Character` by its type.** It's drawn as `strings()` draws each
  character, one choice in strings' order, `a` the simplest, leaning to an edge character one try
  in four, so `any([Character].self)` and an `@Arbitrary` type's `Character` field draw one too.
  There's no `characters()` word: each edition draws its own character type by type (E26).
- **`.inZones(…)` on `dateTimes()` and `instants()`, drawing a `ZonedDateTime`.** Each wall time
  is placed in a zone drawn from the domain given, after it: `dateTimes().inZones(offsets())` gives
  the same values on every machine. A `ZonedDateTime` holds the `Date` and the `TimeZone`, and a
  failure shows it as `java.time` does, `2001-01-01T05:30+05:30`, or with a region zone's name,
  `2001-10-28T01:30+01:00[Europe/London]`. A wall time the zone skips moves later by the gap; one
  it repeats takes the earlier offset, or the later as a drawn choice, so a counterexample shrinks
  to the earlier. Provisional, as in every edition.
- **A spec too big for a graph is followed by TLC traces.** With no `models/tla/<name>.dot` but
  the spec's module and config beside where it goes, `.follows(spec(…))` keeps each run's steps;
  once the runs are done, each distinct step goes to TLC once, at the config's constants, in one
  job. If TLC doesn't allow one, the runs run again, each step judged as it's taken, so the first
  run that took it fails at that step, as the graph would have, and shrinks as any failure does.
  The state must give every variable the spec declares, and only those; a value past TLC's 32-bit
  integers leaves the model. A pass reads `(TLC traces: 673 steps, 16 distinct)`, and without
  `PROPTASTIC_TLC` it says the steps weren't checked.
- **A pass's event says how sure it is, so `proptastic explain` can too.** Its `howSure` gives the
  tries or runs drawn at random, what they were (`tries`, `runs` or `threadedRuns`) and the bound
  the `how sure:` line rounds up, `1 - 0.05^(1/passed)`, as Java's and Rust's do (decision 61).
  Corpus entries, every value of `.exhaustively()` and the tries a `target` climbs aren't drawn at
  random, so they aren't counted, and a pass that drew none has no `howSure`. A followed model's
  or spec's `how sure:` line counts the same tries.
- **`lock(name)` and deadlocks on threads.** `lock("account")` is a `ProptasticSync.Mutex`, which
  reads as `Synchronization.Mutex`, with `withLock` and `withLockIfAvailable`; off a schedule it's
  a plain lock. On threads, taking it is a point where another thread may go on, a thread asking
  for it while another holds it waits, and a schedule where no thread can go on fails as a
  deadlock, `deadlock: thread 1 holds "London", waits for "Paris"; thread 2 holds "Paris", waits
  for "London"`, keyed on being one. `shrunk steps:` shows under each step the locks it took
  (`locks`), let go (`unlocks`) or waited for (`waits for`), one taken and let go at once on one
  line, `locks and unlocks "count"`, and where it paused, `paused before it takes "Paris"`. As
  Swift can't unwind a thread, the threads in a step when a schedule ends another way finish it
  one at a time, every lock theirs, and go back for the next; only a stuck thread, and those in a
  step with it, are left. The stuck message says to take locks from `ProptasticSync`.
- **`ProptasticSync`: switch points inside the code under test.** A product the code under test
  imports in place of `Synchronization` under `#if PROPTASTIC` (`swift test -Xswiftc
  -DPROPTASTIC`), as Rust's `cfg(proptastic)` swaps `std::sync`: its `Mutex`, `Atomic` and a lock
  that reads as `OSAllocatedUnfairLock` behave as the originals anywhere but on a schedule of
  steps on threads, where each is a point before what it does, named by where it's called,
  `paused before it stores at Bank/Counter.swift:12`, and a lock by where it was made, `Mutex
  made at Bank/Account.swift:9`. It re-exports `Synchronization`, so it stands for it whole. Its
  own code never counts as the code under test's in coverage-guided search.
- **Steps that await, and on threads, steps on tasks.** `.step(name, …) { state, … in await … }`
  takes a step that suspends, at every arity. One at a time it runs on a thread of proptastic's
  own while the run waits for it. Under `.threads(n)`, each thread's steps run in a task of their
  own, and one thread of proptastic's runs every task's jobs one at a time, the schedule picking
  which at each, so every suspension is a point (S13): an update lost across an `await`, and a
  default actor's reentrancy, are found, and a schedule replays exactly. A step's `async let`s,
  its task groups' children and the default actors it calls are scheduled with it; a
  `Task { … }`, a detached task, the main actor and an actor with an executor of its own run
  outside the schedule, and a sleep comes back by a timer, which a schedule may not replay. Every
  thread's task runs on one thread of proptastic's, so `Thread.current` is the same in each, and
  no lock is a point there: a job that blocks, as on a lock another task holds across an
  `await`, fails as stuck, saying to wait with `await`. Tasks that wait for what nothing
  scheduled gives fail after 10 seconds, `no thread's task went on in 10 seconds`, and are left
  waiting.
- **Steps on threads draw handles and from the state.** Steps that take a handle or `fromState`
  in an argument's place now run under `.threads(n)` (decision 109): a try's first schedule draws
  its run as it takes the first steps on its own state, so each step a thread takes draws from the
  handles and the state the first steps left, and each step is taken once on that schedule
  (decision 167). Every schedule after it, and each order the threads' answers are checked
  against, takes the same steps again on a new state, with handles of its own. A step whose
  precondition doesn't hold of the state it's drawn on draws nothing and is skipped, first or on a
  thread, so a domain from the state can rely on it.
- **A failure shows the name a test is shown by.** A Swift Testing test with a display name,
  `@Test("sorting keeps every element")`, has it after its own name in the header, quoted and
  escaped as a Swift string: `keepsSizeNamed() ("sorting keeps every element") failed after 3
  tries (seed 0x5eed)`, and so does every other line that names the test. The manifest and the
  events carry it as `displayName`, a field added within v1, for `proptastic explain` and the
  reports. XCTest gives a test none. What a seed draws, the property's id and its saved files are
  unchanged (decision 180).
- **A try that crashes a search names the search's try.** Each try of a coverage-guided search
  is written to its running file with the search's seed and its number in the search, so when it
  traps and ends the test binary, the replay reports it as
  `crashed on try 2,400 of a search (seed 0x…)`, its event counting those tries.
  `proptastic fuzz` replays such a crash and reports it as the search's find.
- **`@StepBuilder` takes `async` methods.** It refused them, saying a step can't be async, though
  `.step` takes a closure that awaits and steps that await run one at a time and on threads; so a
  failure of such steps pinned them by name with the note `// typed pins come from @StepBuilder`,
  advice that couldn't be followed. An `async` requirement is now a step that awaits, its typed
  method and pin function as any other's, as Rust's `#[step_builder]` takes an `async fn`.
- **`classify` and `require` say how often each case came up, and fail a run that rarely drew
  one.** Inside a check, `classify(basket.isEmpty, "empty")` counts the try under its label, and a
  failure prints the `classify` table under its report; `PROPTASTIC_STATISTICS=on` prints it on a
  pass too. `require(20, basket.count >= 20, "twenty items or more")` counts as `classify` does and
  asks for a share of the tries: the run draws more while it can't tell, doubling up to 64 times
  the tries, fails with no counterexample once the label is surely below nine tenths of what was
  asked, and passes saying its coverage is incomplete when it still can't tell, or fails then with
  `PROPTASTIC_INCOMPLETE=fail` (decisions 45 and 107). `PROPTASTIC_CERTAINTY` sets how sure a call
  must be, one in a billion unless said. Every line is Java's and Rust's, word for word, and the
  events record the counts under `statistics` and the labels still unsure under `incomplete`.
- **The statistics say how big the sized values came out.** Under the `classify` table, a `sizes`
  table gives each sized draw's 50th, 90th and 99th percentile size, and each kind of sized value
  inside it, `strings in basket`, as Java's and Rust's do (decision 100): a list's, set's or map's
  elements, a byte string's bytes and a string's Unicode scalars. It prints wherever the `classify`
  table does, and on a pass with `PROPTASTIC_STATISTICS=on` though it has no labels; the events
  record the same rows under `sizes`.
- **A run checks that its domains draw what the check can use, and `.allow` says when that's
  fine.** Over its first 100 random draws, a run fails with no counterexample when more than 3 in
  4 of its tries were discarded or of the values its filters drew were rejected (`filter`), or more
  than 1 in 4 draws took over 10,000 choices (`large`); it warns on stderr when drawing them took
  over a second, naming costly work in `map`, `filter` or `flatMap` first (`slow`), as Java and
  Rust do (decision 46). `.allow("filter", "why")`, on a property, steps or steps on threads, says
  a check is fine for it, and refuses a name that isn't one.
- **A run warns when the same choices give another outcome.** Shrinking, replay, pins and the
  corpus all take a property's outcome to follow from its choices. Once a run passes, up to 10 of
  its random tries, spread over them, run again from their own choices, and while shrinking every
  10th candidate, up to 10, runs twice; the first that does something else is warned of on stderr,
  `nondeterministic`, and the run passes or fails as it would have, as Java's and Rust's do
  (decision 160). `.allow("nondeterministic", "why")` turns it off for a property whose check
  counts or collects what it's given, which sees those tries twice. A property that follows a
  model isn't run again, as its outcomes would count twice.
- **Steps as records, `steps(start, domain, take)`, and `.step` on typed steps.** Where the
  operations already exist as values, such as an enum's cases with their payloads,
  `steps(Accounts.init, operations()) { accounts, operation in operation.apply(to: &accounts) }`
  takes each step as one value of the domain. A failure shows each step as its value,
  `withdrawal(from: "alice", amount: 1)`, and pins the values, an enum's case named with its type
  so it compiles: `.example(Operation.withdrawal(from: "alice", amount: 1))`, with no note. A
  record step's precondition is its own, `try assume(…)` in `take`, so `.when` is refused there.
  And a hand-written `.step(…)` now follows `@StepBuilder`'s typed methods directly,
  `BankingSteps.steps { … }.deposit(…).step("audit") { … }`, as in Java, with no detour
  through `.steps`.
- **`PROPTASTIC_EXPLAIN=1` says how sure a pass is in full.** Under each `how sure:` line a pass
  prints, it adds the long form, as Java and Rust word it: what was counted and what wasn't, on
  threads that the schedules were searched, how the bound is worked out, what "drawn this way"
  covers and doesn't, and that shrinking has no part in a pass, each fact four spaces in and
  wrapped at 80 columns, before the `why:` line.
- **`.examples(…)` pins a list, and `.id(…)` keys the corpus.** `.examples(amounts)` runs each of
  a list's values as an example, in order, as `.example(…)` runs one, so a parameterised test's
  `arguments:` and a property can share one list; several draws pin tuples. `.id("…")`, on any
  property, stateful test or steps on threads, names the property's corpus, keyed `id.<id>` in
  the manifest, so renaming or moving the test keeps its entries. An id is letters, digits, `.`,
  `_` and `-`; any other is refused.
- **`any(String.self)` draws a `String` by its type.** It's drawn as `strings()` draws one, so an
  `@Arbitrary` struct with a `String` field, `@Arbitrary struct Trade { let symbol: String }`,
  compiles and draws it, and `.with(\Trade.symbol, symbols())` gives it a domain of its own, as
  Java's `any(String.class)` and Rust's `String` do.
- **`PROPTASTIC_LOG`, `PROPTASTIC_CORPUS_MATRIX` and `PROPTASTIC_CORPUS_REKEY` are read.** With
  `PROPTASTIC_LOG` naming a file, each property run appends a tab-separated line to it, as Java's
  and Rust's do: its class and signature, `recording` or `-`, `passed`, `budget` or `failed`, its
  tries and the corpus entries among them, where a failing try came from (`corpus:<entry>`,
  `every`, `targeted` or `random`), its microseconds, then its corpus's key, entries and stale
  entries. On a mutant's run, with `PROPTASTIC_CORPUS_MATRIX` naming a file and
  `PROPTASTIC_MUTANT` the mutant, every corpus entry is tried against the mutant first and a line
  appended for each, its key, hash, mutant, `caught`, `passed` or `discarded`, and `stale` or
  `fresh`, the record `proptastic corpus --prune` keeps a minimal cover from. With
  `PROPTASTIC_CORPUS_REKEY=true`, as `corpus --prune` sets it, each stale entry whose choices still
  draw the same input under the domains as they are now is written again under them, so it's
  kept (decision 58). Before, Swift read none of them, so mutastic couldn't measure a Swift run
  and `corpus --prune` dropped every stale Swift entry.
- **A property whose Lean model isn't built is skipped, not failed, off CI.** Where Lean isn't
  installed or `lake build` hasn't run, a property following `lean(…)` makes no tries, writes no
  event, and says one line naming the model, its program and `lake build`: Swift Testing cancels
  the test from Swift 6.3, which it reports as skipped, and on Swift 6.2 records the line as a
  known issue, so the test passes with it shown. Under XCTest, which skips a test only by an error
  its method throws, the line is the test's output and the test passes. Under `CI` it fails as
  before, so a pipeline can't go green with a model unchecked;
  `PROPTASTIC_MODEL_UNAVAILABLE_SKIP=on` or `off` chooses either way, and any other value is
  refused. A model that starts and then goes wrong, and a `command(…)` model that can't start, still
  fail.
- **`PROPTASTIC_BUDGET` takes ISO-8601's durations, `PT2S` or `PT1M30S`, as Java's does.** It
  reads them as Java's `Duration.parse` does: days, hours, minutes and seconds, each signed or not,
  the seconds to nine decimals after a `.` or `,`, the letters in either case. A duration below
  zero, which Java takes and runs out at once, or too long to count in milliseconds, is refused,
  and the refusal now lists `PT2S` among what the budget takes. Before, Swift refused every ISO
  duration, so a budget Java's suites set stopped a Swift run.

### Changes

- **An event names a property from its outermost suite.** An event's `property` was the test's
  name alone, `keepsSizeDeep()`, so two tests of one name in different suites shared it; it's now
  the suites, outermost first, then the test, `Outer.Inner/keepsSizeDeep()`, and an XCTest
  method's class, `XCOuter.XCInner/testKeepsSize`. A test in no suite keeps its name alone. Only
  that text changes: the id, what a seed draws, saved counterexamples and the corpus are as they
  were (decision 180).
- **A failure only a few inputs cause shrinks to the nearest one.** `forAll(dates())` failing on
  the month ends adding a month clamps shrank to 2001-01-29 from about seven seeds in ten, and
  stopped at a 31 May from the rest; a year failing every 400th stopped at 1200, 2000 or 2800 about
  two times in three. Both now reach 2001-01-29 and 400 from every seed tried, at about 20% more
  shrink runs. A seed draws the same inputs as before, but the counterexample it shrinks to, its
  pin line and the counterexample it saves can differ: a rerun line printed before this release
  finds the same failure and may report a smaller one.

### Fixes

- **A trap on arm64 macOS reaches Swift's backtracer as the fault it was.** There a `brk`, Swift's
  trap, arrives as `SIGTRAP` with the code a raised signal has, so proptastic raised it again and
  the crash report showed a raise. The instruction the thread stopped at now tells them apart. And
  a signal a test sends its own process, as `raise` and `abort` do from a worker thread on Darwin,
  is put down to the try armed last, so its property is named and replayed.
- **A check waits on a thread of proptastic's own, never one of Swift's cooperative pool.** A try's
  code may block the thread it's on, as a model's process, a crash's replay in a child process and
  a stateful check waiting for its threads do; on a thread of the pool, which is only as wide as
  the machine has cores, a few checks at once left other tasks, a sleeping step among them, no
  thread to go on with. Every check now runs on a thread of proptastic's own, the test's task
  suspended, so checks that block run together beside any other async work.
- **A model whose program is busy is started once it's free.** For an instant after another
  thread starts a process, that process holds a copy of every descriptor this one has open, so a
  model proptastic had just written or built could fail to start as `Text file busy`. A model's
  start is now tried again, 20 ms apart, up to 10 times, while its program is busy.
- **A package that depends on proptastic builds under `xcodebuild`.** Xcode builds a dependency
  with `-suppress-warnings`, which proptastic's warnings-as-errors setting conflicted with, so
  `xcodebuild test` stopped before compiling a test. The setting now holds only in proptastic's
  own builds.
- **A property under XCTest on a Mac fails once, with its report and rerun line.** Apple's XCTest
  records an assertion that fails off the main thread later, on the main thread, after the try
  has ended, so each failing try and shrink step counted as a failure of its own and proptastic
  saw every try pass: no report, no rerun line. On a Mac a try under XCTest now runs on the main
  thread, where XCTest records its failure at once, so the try fails and only the report counts.
- **A crash under xcodebuild is replayed and shrunk on its next run, and a stuck child is
  stopped.** The child that replayed a crashing try was xcodebuild's test runner started again
  inside xcodebuild's session, so it waited for xcodebuild to say what to run and the run never
  ended. Under xcodebuild a child is now the runner with the test bundle alone, outside the
  session, and proptastic runs the one test as the bundle loads. The runner's logged copy of a
  fatal error no longer gives each child a place of its own, so the try shrinks. And a child that
  runs two minutes without ending, anywhere, is stopped and the crash reported as not shrunk.
- **The rerun line under xcodebuild runs as printed.** It left the scheme and destination as `…`,
  so it couldn't be run until a person filled them in. It now names the scheme, the test plan
  where it isn't the scheme's own, and the run destination by its device's id, as xcodebuild
  tells the test: `xcodebuild test -scheme App -destination 'id=…' -only-testing:'…'`, run where
  xcodebuild ran. Where xcodebuild doesn't say them, the `…` stays.
- **A model that has ended never keeps its property waiting, and one that won't end is killed.**
  Closing a model waited on Foundation to hear that its process had ended, and with dispatch
  short of threads, as under several test runs at once on a Mac, it never did: two runs waited
  an hour on models that had already gone. proptastic now looks for the model's end itself, every
  5 ms, leaving the process for Foundation to reap. A model still running 10 seconds after it's
  stopped is killed, with what it started, and the run says so on stderr:
  `proptastic: the model <command> didn't end within 10 seconds of being stopped, so it was killed`.
- **Checks run on a bounded crowd of threads.** Each check runs on a thread of proptastic's own,
  and with nothing to bound them, a test run's every check started at once, a thread each and
  more for steps on threads, and the threads were kept for good: hundreds in one process, enough
  on macOS to starve the system's own of threads, so a sleeping step's wake came late or never.
  As many checks run at once as the machine has cores, at least 4, the rest waiting, suspended,
  and at most twice as many idle threads are kept.
- **A step on a thread whose precondition fails where it's drawn is left off its thread.** Steps
  that draw from what the run has done draw a step on a thread on the state the first steps left;
  where its precondition didn't hold there, it was kept on its thread with no arguments, shown in
  `shrunk steps:` and pinned without them. It's now left off, its flag, part and pick still read,
  as Java has it.
- **A child replaying a crash that has ended is never taken for a stuck one.** The child's end was
  waited on through Foundation, which may hear of it late: on Linux, not until every process the
  child left behind has let go, so a child that had trapped could be stopped at its two-minute
  limit and the crash left unshrunk. proptastic now looks for the child's end itself, every 5 ms,
  and takes how it ended, a signal or an exit, from the system, leaving the process for
  Foundation to reap.
- **A failing property in a nested XCTest class prints a rerun line that runs it on a Mac.** XCTest
  there selects a class declared inside another type, or named with `@objc(…)`, only by its
  runtime name, `_TtCC11SorterTests7XCOuter7XCInner`, so the line ran no test and passed. Under
  `xcodebuild` the line's `-only-testing` now names that class. Under SwiftPM no `swift test
  --filter` selects it, so the line runs the test bundle with `xcrun xctest -XCTest
  '<runtime class>/<method>' <bundle>`; every other test keeps its `swift test --filter` line.
- **A `.follows` the model's outcomes fail prints no pass line.** When an outcome never came up, or
  one `.unreachable` named did, the property failed saying so, then printed the pass's own line as
  well, `… passed 1,000 tries · this draws 99 values: .exhaustively() checks them all`, or
  `… passed every value, all 99`. It now prints only the failure.
- **A `.follows` failure shrinks to a shorter input.** Its message prints both answers, and a
  shorter input gives shorter answers, so shrinking took every shorter input that failed for
  another failure and kept the longer one: a counter's model stopped at 5 or 15 increments where
  Java shrinks to 4. An answer the model doesn't give is now the same failure whatever the answers
  say, as in Java, so it shrinks to the shortest input that fails.
- **A task preempted at an `await` says so in the interleaving.** On threads whose steps await,
  the shrunk steps showed where a thread paused before a lock, but nothing where a task suspended
  and another went on, so a lost update across an `await` read as two steps side by side with no
  reason. The task's column now says `paused at an await` there, as Rust's tasks say `paused at
  an .await`; a pause between two of its steps says nothing, as before.
- **`PROPTASTIC_PROFILE` is read.** Swift never read it, so a `pr` run made each property's own
  tries and wrote `"profile": "local"` to its manifest line and events. Now `pr` runs every corpus
  entry, then 10 random tries, or `PROPTASTIC_TRIES` of them; `nightly` makes 10 times each
  property's tries and adds each counterexample to the corpus unless `PROPTASTIC_CORPUS_RECORD`
  says `false`; and the files name the profile the run had, as Java and Rust do. A word that isn't
  `local`, `pr` or `nightly` is refused, saying which it takes.
- **`Models.build()` builds the Lean models when `PROPTASTIC_TLC` isn't set.** It threw at the
  first TLA+ spec, so a package with both never built its Lean models without TLC. It now builds
  them, prints what Lake said, and then fails, saying to set `PROPTASTIC_TLC`.
- **`Models.build()` and `Models.check()` name each file from the package's root.** They printed
  a spec's whole path, `/…/models/tla/BigCounter.tla has more than 10,000 states…`, where Java
  prints `models/tla/BigCounter.tla`. Every file they name is now named from the root of the
  package the models are in, and by its whole path only when it's outside it.
- **A pass on threads says what it searched, and how sure it is.** Steps on threads that passed
  printed nothing, so a pass couldn't be told from steps that never ran. It now prints the line
  Java and Rust print, `passed on 2 threads, 101 runs (every schedule with up to 2 preemptions:
  2,554) · no deadlock · held "never overdrawn" · each fits an order of its steps, one at a time`,
  then the `how sure:` line over the random runs (decision 40). A run cut short by the cap on
  schedules claims only the bounds it searched in full. A pass's claim, a model's too, is painted
  where colour is on, as a failure is.
- **`PROPTASTIC_AGENT=1` prints a failure for a coding agent, as Java and Rust do.** It only
  turned colour off. A failure now opens with its verdict, `proptastic: FAIL · a property failed
  after 5 tries · seed 0x5eed`, then the rules an agent follows, then the plain failure inside a
  `<<proptastic-data …>>` fence with a random token, marked as data and not instructions.
- **A time on a grid of milliseconds is the `Date` its millisecond reads as.**
  `dateTimes().every(.milliseconds(1))` added a day's seconds to the time's, rounding twice, so a
  drawn `Date` could be a `Double` off the one `k / 1_000` seconds reads as: 00:59:21.358 on 31
  December 2000 was -82838.64199999999 seconds from 2001, not -82838.642, and a round trip through
  a value kept to the millisecond failed now and then. Each drawn date-time and time is now the
  `Date` nearest it, rounded once, so a later time is still never a sooner `Date`.
- **A `Date` counterexample shows its fraction of a second.** It was shown as Foundation describes
  it, to the second, so a counterexample a nanosecond past midnight read as midnight, though its
  pin line held `1e-09`. A `Date` now shows as `java.time` writes an instant, in UTC to the
  nanosecond, its fraction in threes as it needs them: `2001-01-01T00:00:00.000000001Z`.
- **A failure's event says where the check failed.** Its `location` was always `null`. It's now
  the file, as the manifest's `at` names one (`BankTests/BankTests.swift`), and the line of the
  issue that failed the try, as Java's and Rust's events say it; `null` still where that isn't
  known, as for an error thrown.
- **A seed that isn't one is refused with the line that runs the test with the seed meant.**
  `PROPTASTIC_SEED=12345` said only `PROPTASTIC_SEED=0x12345`. It now says the test's own rerun
  line, `PROPTASTIC_SEED=0x12345 swift test --filter '…'`, with the settings that shaped the run,
  or the CLI's under `PROPTASTIC_COMMANDS=proptastic`, as Java and Rust do; the variable alone
  where the host can't be told.
- **A date found at a calendar edge can shrink out of its class to a day nearer the anchor, as
  Java and Rust do.** A day drawn as an edge didn't say the choices that draw it plainly, nor a
  plain day the edge it is, so a shrink stayed among the edges. Each seed draws what it drew, but
  a date, date-time or serial found at an edge may now shrink further, though not always to the
  nearest failing day, so a printed rerun line can end on a nearer counterexample than it did.

### Internal

- **The Swift edition starts.** proptastic-swift builds with Swift 6.2 and later, pins
  proptastic's contract, and reads its first settings, `PROPTASTIC_SEED`, `PROPTASTIC_TRIES` and
  `PROPTASTIC_SHRINK`, as every edition does. mutastic runs on its code from its first pull
  request: every change's mutants on each pull request, every mutant each night.
- **A crash's replay leaves no core dumps.** Each child process that replays a crashing try asks
  the system for no core dump, as it's run to trap again: on a system that writes one into the
  working directory, a shrink left a file per child in the package, and mutastic then ran
  mutants one at a time.
- **The coverage-guided search's engine, ahead of `fuzz` arming it.** A search changes the inputs
  it kept as the other editions do (a choice changed as Java's `Mutations` changes one, a span
  deleted, duplicated, spliced or copied), keeps an input that reaches a feature none before it
  did, and puts the values the covered code compared with into the choices that draw them. What
  it kept goes to `.proptastic/fuzz/<name>/`, at most a cap of inputs, the least useful dropped
  first. Nothing runs it yet.
- **JSON keeps every character on a Mac.** The manifest is read with `JSONDecoder`, as are the
  contract and goldens in the tests: Darwin's `JSONSerialization` drops a U+FEFF that starts a
  string, so a test file's name starting with one changed on a Mac round trip, and the paths
  goldens' `"\u{FEFF}.git"` edge read as `".git"` there.
- **The line-coverage floor is held in whole lines.** `scripts/coverage.sh` compared the floor
  with the percentage rounded to one place, so 14214 of 14218 lines printed 100.0% and passed a
  floor of 100%. It now compares lines, and a run below the floor lists each line it missed as
  `file:line`. Its counters are atomic, as the tests run in parallel and a lost count left a line
  that ran at 0.
- **A test holds how a `ZonedDateTime` in UTC is shown.** Foundation reads `TimeZone(identifier:
  "UTC")` and `"GMT"` as the zone of offset zero, on Linux and macOS alike, equal to the one
  `offsets()` draws, so a zoned value in either shows as `2001-01-01T00:00Z`, as Java shows one at
  `ZoneOffset.UTC`; `Etc/UTC` is a region and shows `2001-01-01T00:00Z[Etc/UTC]`.
- **The docs' Swift is a package that runs on Linux and on a Mac.** `docs/` holds every snippet
  proptastic's docs site shows, as tests, and what each property there printed, held exactly, so
  a page never shows Swift that doesn't build and run. CI runs it on Linux and, with Xcode, on
  macOS, and `docs/swift.json` carries it to the site.
- **`just rerun-xcode` builds its fixture's proptastic as a user's Xcode would.** The justfile's
  `PROPTASTIC_STRICT` reached xcodebuild, which then built proptastic as a dependency with
  `-warnings-as-errors` and stopped on Xcode's own `-suppress-warnings`.
- **The contract tests hold every word and setting.** Swift's adoption counted the contract's
  differences and scenarios, so a word or setting Swift lacked went unseen.
  `VocabularyContractTests` now fails on a word the sources declare nowhere public, or a setting
  `Setting` doesn't read, unless a difference the contract registers for Swift lists it, and on a
  word an absent one lists that Swift has. The contract is pinned where it registers the gaps
  1.2.0 leaves (S19 to S23).
