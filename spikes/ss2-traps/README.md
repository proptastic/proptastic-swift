# SS2 spike: a try that traps

Spike for the Swift edition plan (vault: `reports/Proptastic Swift edition plan.md`, section 3,
and Q5, decided by Brian on 12 Dec: shrink a crash by child-process replay). Not proptastic's
design: just enough code to see that it works. Run on the 5090 (Linux x86_64) in
`swift:6.2-noble` (6.2.4), 12 Dec 2026:

```sh
docker run --rm -v "$PWD":/w -w /w swift:6.2-noble bash -lc \
  'swift test --filter crashing; swift test --filter crashing'
```

## What happens

An index out of range, a force unwrap or a `precondition` traps, and there's no unwinding to
catch: the whole test process ends, and every test running beside it with it (`neighbour()`
never finished).

**Run 1, the crash.** Before each try, the library writes the input to a file of the test's own,
and points a per-thread slot (`pthread_setspecific`) at a message made ready in advance. A
handler for `SIGILL`, `SIGTRAP`, `SIGSEGV`, `SIGBUS` and `SIGABRT` only reads that slot and calls
`write` (async-signal-safe), then hands on to the handler that was there before, Swift's own
backtracer:

```
Swift/ContiguousArrayBuffer.swift:691: Fatal error: Index out of range
proptastic: crashing() crashed on a try ([18, 9, 13, 6]); run it again to shrink it
*** Program crashed: Illegal instruction at 0x00007f2239ce2d76 ***
Thread 2 crashed:
…
error: Exited with unexpected signal code 4
```

The handler also writes `crashed` into the test's file, so only the test whose thread trapped is
marked; other tests' files, mid-try when the process ended, aren't.

**Run 2, the shrink.** The test finds its file marked `crashed` and replays in child processes:
the test binary (`CommandLine.arguments[0]`, here
`.build/…/debug/ss2-trapsPackageTests.xctest --testing-library swift-testing`), filtered to this
one test by its escaped `Test.current.id`, with the input in an environment variable. A child
runs that input only; a child that dies of a signal crashed.

```
✘ Test crashing() recorded an issue …
↳ property crashed
    xs = [10]
    (shrunk in 13 child processes)
```

13 children in 0.19 s, about 15 ms each, with `SWIFT_BACKTRACE=enable=no` in the children.

## What it means for the library

- **Q5's design holds on Linux:** a crash can be named on the run it happens and shrunk on the
  next, with no help from the user. The CLI's `run` (SH7) can rerun the test itself, so a user of
  `proptastic run` sees the shrunk input in one command.
- **Filter a child by the test's id, not its name:** Swift Testing's `--filter` matches against
  the whole id (`Module.Suite/test()/File.swift:line:column`); `^crashing\(` matched nothing.
- **The input isn't needed in the file:** a seed's tries are deterministic, so the seed and the
  try's index would do, as the plan says. The spike wrote the input to keep it simple.
- **The per-try cost** is a `pwrite` of one line: 100 passing tries took under 5 ms in all.
- **Chaining:** the handler saves the old `sigaction` and calls it, so Swift's backtrace is still
  printed, after proptastic's line.
- **Parallel tests:** the handler marks only the crashing thread's test, so a test that was merely
  running beside it isn't replayed. Each of them simply didn't finish, as Swift Testing says.

## Left for the Mac

- macOS: `swiftpm-testing-helper` as `argv[0]` (the child must be started the same way, with
  `DYLD_*` set, as mutastic-swift learned) and `SIGTRAP` on arm64.
- `xcodebuild test`: where the test's file goes (not the package's directory) and how a child is
  started (`xcodebuild test-without-building -only-testing`, or the `.xctest` bundle through
  `xctest`).
- The iOS simulator (Q4): the file lands in the simulator's sandbox; replay from the CLI.
