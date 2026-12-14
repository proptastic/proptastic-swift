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
# Split, unquoted, into its arguments. The tests run in parallel, and a counter bumped by two
# threads at once can lose a bump: a branch's count is often its function's less its other
# branches', so one lost bump can leave a branch that ran at 0. Atomic counters keep each bump.
atomic="-instrprof-atomic-counter-update-all"
clang="-Xcc -fprofile-instr-generate -Xcc -fcoverage-mapping -Xcc -mllvm -Xcc $atomic"
clang="$clang -Xswiftc -Xllvm -Xswiftc $atomic"
# Quiet, but a failing run says which tests failed and why, rather than failing unexplained.
tests=$(mktemp)
trap 'rm -f "$tests"' EXIT
if ! swift test --enable-code-coverage $clang --quiet > "$tests" 2>&1; then
  grep -E '✘|error:|Fatal error' "$tests" | grep -v 'known issue' || tail -40 "$tests"
  echo "the tests failed, so their coverage isn't measured" >&2
  exit 1
fi
# Each line in Sources/ the tests never ran, as file:line, as the summary counts them: llvm-cov
# sums its lines over functions, so a closure that never ran, `?? fallback`'s among them, misses
# its lines though the line around it ran. Those are the functions whose every instantiation's
# count is 0; the rest are the lines lcov writes as `DA:<line>,0` under a file's `SF:`.
uncovered() {
  root=$(pwd)/
  jq -r --arg root "$root" '
    [.data[0].functions[] | select(.filenames[0] | startswith($root + "Sources/"))]
    | group_by([.filenames[0], .regions[0][0], .regions[0][1]])[] | select(all(.count == 0))
    | .[0] | (.filenames[0] | ltrimstr($root)) as $file
    | range(.regions[0][0]; .regions[0][2] + 1) | "\($file):\(.)"' "$1"
  profile=$(dirname "$1")/default.profdata
  binary=$(find "$(dirname "$(dirname "$1")")" -maxdepth 1 -name '*PackageTests.xctest' | head -1)
  llvm-cov export -format=lcov -instr-profile="$profile" "$binary" | awk -v root="$root" '
    /^SF:/ { file = substr($0, 4); mine = index(file, root "Sources/") == 1 }
    mine && /^DA:/ && /,0$/ {
      split(substr($0, 4), place, ",")
      print substr(file, length(root) + 1) ":" place[1]
    }'
}
json=$(swift test --show-codecov-path $clang)
summary=$(jq -r --arg root "$(pwd)/Sources/" '
  [.data[0].files[] | select(.filename | startswith($root)) | .summary.lines]
  | { covered: (map(.covered) | add), count: (map(.count) | add) }
  | "\(.covered) \(.count)"' "$json")
covered=${summary% *}
count=${summary#* }
percent=$(awk -v c="$covered" -v n="$count" 'BEGIN { printf "%.1f", n ? 100 * c / n : 0 }')
# Held in whole lines, not the rounded percentage: 14214 of 14218 prints 100.0%, under 100.
if [ $((covered * 100)) -ge $((floor * count)) ]; then
  echo "line coverage $percent% ($covered of $count lines in Sources/), at or above the floor of $floor%"
else
  echo "line coverage $percent% ($covered of $count lines in Sources/) is below the floor of $floor%" >&2
  echo "$((count - covered)) lines uncovered:" >&2
  uncovered "$json" | sort -t: -k1,1 -k2,2n -u >&2
  exit 1
fi
