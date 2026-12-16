#!/bin/sh
# Runs under `xcodebuild` what `scripts/rerun-check.sh` runs under SwiftPM, as a Mac's Xcode
# user meets it. The fixture's properties fail, and the rerun line each framework's report prints
# (E3), its settings written `TEST_RUNNER_PROPTASTIC_…` as only those reach a test there (S12),
# must run that one test again and fail it from the same seed with the same counterexample; and a
# property whose try traps must be named with its seed and rerun line, and its next run must
# replay the try in child processes, shrink it and report it as any failure (S10).
#
# Each line runs as printed, in the fixture, with options added at its end that only keep the
# build in the check's own folder. Set XCODEBUILD_SETTINGS to add build settings to every run,
# such as `SWIFT_SUPPRESS_WARNINGS=NO`.
#
#   sh scripts/rerun-xcode-check.sh
set -eu
if [ "$(uname -s)" != Darwin ]; then
  echo "rerun-xcode-check runs only on macOS, where xcodebuild is: this is $(uname -s)" >&2
  exit 1
fi
# The fixture depends on proptastic as a user's package does, so it builds proptastic as theirs
# would. The justfile's PROPTASTIC_STRICT would reach xcodebuild and turn on
# `-warnings-as-errors` for proptastic as a dependency, which Xcode refuses beside its own
# `-suppress-warnings` for ProptasticSync and ProptasticModels.
unset PROPTASTIC_STRICT
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ln -s "$(pwd)" "$work/proptastic"
cp -R Fixtures/Rerun "$work/rerun"
fixture=$work/rerun
# A property whose try traps on a drawn index of 10 or more, written beside the fixture's own so
# `rerun-check.sh`, whose run a trap would end, never meets it.
cat > "$fixture/Tests/RerunTests/Table.swift" << 'EOF'
import Proptastic
import Testing

@Suite struct Table {
  @Test func readsEveryIndex() async {
    await forAll(lists(0...19)).check { digits in
      let table = Array(repeating: 0, count: 10)
      for digit in digits { _ = table[digit] }
    }
  }
}
EOF
# What every run adds at its end, so what it builds stays in the check's folder; and what the first
# run of each part is told to build and where.
options="-derivedDataPath '$work/derived' -resultBundlePath '$work/results' -jobs 2 \
${XCODEBUILD_SETTINGS:-}"
scheme="-scheme rerun-Package -destination 'platform=macOS'"
# Each run starts from no saved counterexample, so the seed alone reproduces the failure; the
# corpus is off, so no example found before is tried first.
export TEST_RUNNER_PROPTASTIC_DIR="$work/proptastic-dir"
export TEST_RUNNER_PROPTASTIC_CORPUS=off
# A run of the child processes S10 starts can wait for ever; a run that takes longer fails.
limit=600

# Stops the process $1 and every process below it, the children it started first.
stop() {
  for child in $(pgrep -P "$1"); do stop "$child"; done
  kill -9 "$1" 2> /dev/null || true
}

# Runs the command $1 in the fixture, writing what it said to $2, its exit status its own; past
# the limit, it's stopped, and the check fails. Each run writes a result bundle of its own.
run() {
  rm -rf "$work/results"
  (cd "$fixture" && exec sh -c "$1" > "$2" 2>&1) &
  ran=$!
  (sleep "$limit" && stop "$ran") > /dev/null 2>&1 &
  watch=$!
  status=0
  wait "$ran" || status=$?
  stop "$watch"
  if [ "$status" -gt 128 ]; then
    echo "the run took more than $limit seconds, and was stopped: $1" >&2
    cat "$2" >&2
    exit 1
  fi
  return "$status"
}

first=$work/first.txt
if run "xcodebuild test $scheme -skip-testing:RerunTests/Table $options" "$first"; then
  echo "the fixture's properties passed, so there's no rerun line to run" >&2
  exit 1
fi

# The rerun line ending in $2 that $1's report in $3 printed, and the command that runs it.
printed() {
  line=$(grep -o "rerun: TEST_RUNNER_PROPTASTIC_SEED=.*$2" "$3" | head -n 1 | sed 's/^rerun: //')
  if [ -z "$line" ]; then
    echo "$1's report printed no rerun line written for xcodebuild:" >&2
    cat "$3" >&2
    exit 1
  fi
  case $line in
    *" xcodebuild test -scheme rerun-Package -destination 'id="*"' -only-testing:"*) ;;
    *)
      echo "$1's rerun line doesn't name the scheme and the device: $line" >&2
      exit 1
      ;;
  esac
  seed=$(echo "$line" | sed 's/^TEST_RUNNER_PROPTASTIC_SEED=\(0x[0-9a-f]*\) .*/\1/')
  command="$line $options"
}

# Runs the rerun line ending in $2 that $1's report printed, and checks it ran $1 alone, as the
# output's line matching $3 says, failing again from the same seed with the same counterexample.
rerun() {
  printed "$1" "$2" "$first"
  counterexample=$(grep -A 1 "$1 failed after .* (seed $seed)" "$first" | sed -n 2p)
  rm -rf "$TEST_RUNNER_PROPTASTIC_DIR"
  again=$work/again.txt
  echo "running: $line"
  if run "$command" "$again"; then
    echo "the rerun line passed: it ran no failing test" >&2
    exit 1
  fi
  if ! grep -q "$3" "$again" || ! grep -q "$1 failed after .* (seed $seed)" "$again" \
    || ! grep -qF "$counterexample" "$again"; then
    echo "the rerun line didn't run $1 alone, failing from $seed with$counterexample:" >&2
    cat "$again" >&2
    exit 1
  fi
  echo "the rerun line ran $1 alone, and it failed again from $seed with$counterexample"
}

rerun "keepsBalance()" "keepsBalance()'" "Test run with 1 test "
rerun "testKeepsBalance" "testKeepsBalance'" "Executed 1 test, with 1 failure"
rerun "testHoldsBalance" "testHoldsBalance'" "Executed 1 test, with 1 failure"

# S10: the crash names the property, its seed and its rerun line; the line's run replays the try
# in child processes, shrinks it and reports it as any failure.
rm -rf "$TEST_RUNNER_PROPTASTIC_DIR"
crash=$work/crash.txt
if run "xcodebuild test $scheme -only-testing:RerunTests/Table $options" "$crash"; then
  echo "the trapping property passed" >&2
  exit 1
fi
if ! grep -q "Fatal error: Index out of range" "$crash" \
  || ! grep -q "proptastic: readsEveryIndex() crashed (seed 0x[0-9a-f]*); its next run replays" \
    "$crash"; then
  echo "the crash didn't name readsEveryIndex() and its seed:" >&2
  cat "$crash" >&2
  exit 1
fi
printed "readsEveryIndex()" "readsEveryIndex()'" "$crash"
next=$work/next.txt
echo "running: $line"
if run "$command" "$next"; then
  echo "the crash's next run passed" >&2
  exit 1
fi
if ! grep -q "readsEveryIndex() crashed on try [0-9]* (seed $seed), shrunk in" "$next" \
  || ! grep -qF "  shrunk counterexample: [10]" "$next"; then
  echo "the crash's next run didn't replay readsEveryIndex() from $seed and shrink it to [10]:" >&2
  cat "$next" >&2
  exit 1
fi
echo "the crash's next run replayed readsEveryIndex() from $seed in child processes, and shrank it"
