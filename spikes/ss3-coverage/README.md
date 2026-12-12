# SS3 spike: coverage through SwiftPM

Spike for the Swift edition plan (vault: `reports/Proptastic Swift edition plan.md`, section 3,
and Q7, decided by Brian on 12 Dec: fuzz on Linux first, macOS where Xcode's toolchain has the
flags). Not proptastic's design: just enough code to see what works. Run on the 5090 (Linux
x86_64) in `swift:6.2-noble` (6.2.4), 12 Dec 2026:

```sh
F="-Xswiftc -Xfrontend -Xswiftc -sanitize=fuzzer \
   -Xswiftc -Xfrontend -Xswiftc -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp"
docker run --rm -v "$PWD":/w -w /w swift:6.2-noble swift test --scratch-path .build/cov $F
```

## The flags

| Flags given to `swiftc` | Result |
|---|---|
| `-sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp` | Refused: "requires a sanitizer to be enabled" |
| `-sanitize=undefined` beside it | Refused: unsupported on Linux |
| `-sanitize=fuzzer` (driver) | Instruments as wanted, but the driver also links libFuzzer, whose `main` a test binary can't have |
| **`-Xfrontend -sanitize=fuzzer -Xfrontend -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp`** | **Instruments, and links with no libFuzzer**: the callbacks come from the package's own C target |

The instrumented objects call `__sanitizer_cov_8bit_counters_init`, `__sanitizer_cov_pcs_init`
and the `__sanitizer_cov_trace_(const_)cmp1/2/4/8` family. A small C target (`Probes`) defines
them all, plus `trace_switch`, `trace_div4/8`, `trace_gep` and `trace_pc_indir` so any of them
links. That target is proptastic's only C, and its only unsafe code, as `proptastic-probes` is
Rust's.

## What it sees

- **Counters:** the whole test binary registers as one range (it's linked statically, so every
  module's counters share one section): 3,737 counters in debug, 2,697 in release.
- **Per module, by symbol:** each counter's PC (from the PC table) is looked up in the
  executable's own symbol table (`/proc/self/exe`'s `.symtab`), and the Swift module is read from
  the mangled name (`$s3Lib5parse…` is `Lib`). Debug: `Lib=13, CoverageTests=56,
  ss3_coveragePackageTests=3501, FoundationEssentials=29, ?=118`, 19 PCs with no symbol. So the
  denominator, "branches of loaded in the covered packages", is the counters whose module is one
  of the package's own targets, as decision 66 wants.
- **Which counters a try reached** tells the paths apart, as fuzzing needs: `parse` has 6
  counters; `[1, 2, 3, 4]` reached 98 and 102, `0xCAFEBABE` reached 98 and 100, and the longer
  `0xCAFEBABE…` reached 98 and 99.
- **Compares:** `magic == 0xCAFE_BABE` is traced as a const compare with `0xcafebabe`, on every
  input long enough to reach it (`[1]` returns before it, and isn't traced).

## What it costs

`busy(5_000_000)` twenty times:

| Build | Plain | Instrumented | Ratio |
|---|---|---|---|
| debug | 0.187 s | 0.373 s | 2.0x |
| release | 0.057 s | 0.103 s | 1.8x |

That's counters and compares together, on a loop of nothing but compares. Rust measured 1.2x with
compares (RS2): Swift's tracing counts every compare the specialised stdlib code makes too.

## What it means for the library

- **Linux: yes,** on 6.2 (the floor) with the frontend flags, so decision 69's search runs in the
  test process as in Rust.
- **Every target is instrumented** (`-Xswiftc` reaches dependencies too); the scope comes from the
  module names afterwards, not from the build. The cost is paid in dependencies as well.
- **The build gets its own scratch path** (`--scratch-path .build/proptastic-coverage`), so the
  instrumented build never replaces the user's.
- **The compare table must be per try and larger than the spike's ring of 64:** the specialised
  stdlib code in the test module makes thousands of compares around a try, so a small ring loses
  the one that matters.
- **The symbol lookup is per OS:** ELF's `.symtab` on Linux; Mach-O's symbol table (or `dladdr`
  with exported symbols) on macOS.

## Left for the Mac

- Whether Xcode's `swiftc` takes `-Xfrontend -sanitize=fuzzer` and the coverage options, and
  whether the Mach-O sections call the init callbacks the same way (Q7).
- Linux aarch64 (expected the same).
