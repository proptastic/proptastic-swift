#!/bin/sh
# Runs the tests measured and fails below the line-coverage floor, counting only the library's
# own sources: SwiftPM has no floor of its own. A floor is set where the code is, then held:
# raise it as tests cover more, never lower it to make a build pass.
#
#   sh scripts/coverage.sh 95
#
# SwiftPM measures Swift alone, so the C of the coverage probes (Sources/ProptasticProbes) is
# measured by clang's own flags, given to each C compile with -Xcc, and held to the same floor.
set -eu
floor=$1
# Split, unquoted, into its four arguments.
clang="-Xcc -fprofile-instr-generate -Xcc -fcoverage-mapping"
# Quiet, but a failing run says which tests failed and why, rather than failing unexplained.
tests=$(mktemp)
trap 'rm -f "$tests"' EXIT
if ! swift test --enable-code-coverage $clang --quiet > "$tests" 2>&1; then
  grep -E '✘|error:|Fatal error' "$tests" | grep -v 'known issue' || tail -40 "$tests"
  echo "the tests failed, so their coverage isn't measured" >&2
  exit 1
fi
json=$(swift test --show-codecov-path $clang)
summary=$(jq -r --arg root "$(pwd)/Sources/" '
  [.data[0].files[] | select(.filename | startswith($root)) | .summary.lines]
  | { covered: (map(.covered) | add), count: (map(.count) | add) }
  | "\(.covered) \(.count)"' "$json")
covered=${summary% *}
count=${summary#* }
percent=$(awk -v c="$covered" -v n="$count" 'BEGIN { printf "%.1f", n ? 100 * c / n : 0 }')
if awk -v p="$percent" -v f="$floor" 'BEGIN { exit !(p >= f) }'; then
  echo "line coverage $percent% ($covered of $count lines in Sources/), at or above the floor of $floor%"
else
  echo "line coverage $percent% ($covered of $count lines in Sources/) is below the floor of $floor%" >&2
  exit 1
fi
