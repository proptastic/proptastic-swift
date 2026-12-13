#!/bin/sh
# Runs the probes' tests in a build with sanitizer coverage (E22), where the compiler calls the
# probes' callbacks as a plain build never does: inline 8-bit counters, the PC table and
# trace-compares, given to the frontend so the driver links no libFuzzer (the SS3 spike). The
# build has a scratch path of its own, so it never replaces the plain one. The tests are compiled
# only into this build (`PROPTASTIC_INSTRUMENTED`), so it fails when it runs none; the variable
# also leaves the macros out of the package, as Package.swift says.
#
#   sh scripts/probes.sh
set -eu
log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
PROPTASTIC_INSTRUMENTED=1 swift test --scratch-path .build/proptastic-coverage --filter InstrumentedTests \
  -Xswiftc -DPROPTASTIC_INSTRUMENTED \
  -Xswiftc -Xfrontend -Xswiftc -sanitize=fuzzer \
  -Xswiftc -Xfrontend -Xswiftc -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp \
  > "$log" 2>&1 || status=$?
grep -E '✘|Test run with|error:' "$log" || true
if [ "$status" -ne 0 ]; then
  echo "the probes' tests failed in the build with sanitizer coverage" >&2
  exit "$status"
fi
if ! grep -qE 'Test run with [1-9][0-9]* tests? .*passed' "$log"; then
  echo "the build with sanitizer coverage ran none of the probes' tests" >&2
  exit 1
fi
