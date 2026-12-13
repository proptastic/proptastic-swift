#!/bin/sh
# Runs the rerun line a failure prints, once, as decision 16 asks of each edition: the fixture's
# two properties fail, and the line `keepsBalance()`'s report prints must run that test alone,
# not `keepsBalanceAfterAll()` beside it, and fail it again from the same seed.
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
line=$(grep -o "rerun: .*keepsBalance\\\\('" "$first" | head -n 1 | sed 's/^rerun: //')
if [ -z "$line" ]; then
  echo "keepsBalance()'s report printed no rerun line:" >&2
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
if ! grep -q "Test run with 1 test " "$again" || ! grep -q "keepsBalance() failed after .* (seed $seed)" "$again"; then
  echo "the rerun line didn't run keepsBalance() alone, failing from $seed:" >&2
  cat "$again" >&2
  exit 1
fi
echo "the rerun line ran keepsBalance() alone, and it failed again from $seed"
