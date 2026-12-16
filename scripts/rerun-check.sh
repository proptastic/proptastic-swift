#!/bin/sh
# Runs the rerun line a failure prints, once for each framework, as decision 16 asks of each
# edition: the fixture's properties fail, and the line `keepsBalance()`'s report prints must run
# that test alone, not `keepsBalanceAfterAll()` beside it, and fail it again from the same seed;
# and so for XCTest's `testKeepsBalance`, and on a Mac `testHoldsBalance` in a nested class.
#
#   sh scripts/rerun-check.sh
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ln -s "$(pwd)" "$work/proptastic"
cp -R Fixtures/Rerun "$work/rerun"
fixture=$work/rerun
first=$work/first.txt
again=$work/again.txt
# Each run starts from no saved counterexample, so the seed alone reproduces the failure.
export PROPTASTIC_DIR="$work/proptastic-dir"
if (cd "$fixture" && swift test > "$first" 2>&1); then
  echo "the fixture's properties passed, so there's no rerun line to run" >&2
  exit 1
fi

# Runs the rerun line ending in $2 that $1's report printed, and checks it ran $1 alone, as the
# output's line matching $3 says, failing again from the same seed.
rerun() {
  line=$(grep -o "rerun: .*$2" "$first" | head -n 1 | sed 's/^rerun: //')
  if [ -z "$line" ]; then
    echo "$1's report printed no rerun line:" >&2
    cat "$first" >&2
    exit 1
  fi
  seed=$(echo "$line" | sed 's/^PROPTASTIC_SEED=\(0x[0-9a-f]*\) .*/\1/')
  rm -rf "$PROPTASTIC_DIR"
  echo "running: $line"
  if (cd "$fixture" && sh -c "$line" > "$again" 2>&1); then
    echo "the rerun line passed: it ran no failing test" >&2
    exit 1
  fi
  if ! grep -q "$3" "$again" || ! grep -q "$1 failed after .* (seed $seed)" "$again"; then
    echo "the rerun line didn't run $1 alone, failing from $seed:" >&2
    cat "$again" >&2
    exit 1
  fi
  echo "the rerun line ran $1 alone, and it failed again from $seed"
}

rerun "keepsBalance()" "keepsBalance\\\\('" "Test run with 1 test "
rerun "testKeepsBalance" "testKeepsBalance\\\$'" "Executed 1 test, with 1 failure"
# A class declared inside another, on a Mac alone, as SwiftPM can't build one on Linux: XCTest
# selects it by its runtime name alone, so the line is Apple's `xctest` given that name and the
# bundle, the line's whole rest.
if [ "$(uname -s)" = Darwin ]; then
  rerun "testHoldsBalance" "testHoldsBalance.*" "Executed 1 test, with 1 failure"
fi
