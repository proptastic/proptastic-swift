#!/bin/sh
# How long the library takes to run a property, scenario by scenario, each in a process of its own:
#
#   sh scripts/bench.sh [--slow] [--release] [scenario…]
#
# A name picks every scenario it's part of; --slow adds those that take minutes; --release builds
# optimised, where a person's own `swift test` is a debug build, as this is without it.
set -eu
cd "$(dirname "$0")/../bench"
slow=no
built=debug
names=
for word in "$@"; do
  case $word in
    --slow) slow=yes ;;
    --release) built=release ;;
    -*) echo "bench: $word isn't an option: --slow or --release" >&2 && exit 2 ;;
    *) names="$names $word" ;;
  esac
done
# Release leaves testability off, which the library's tests need and this doesn't.
swift build --build-tests -c "$built" >&2

picked() {
  [ -z "$names" ] && return 0
  for name in $names; do
    case $1 in *"$name"*) return 0 ;; esac
  done
  return 1
}

files=$(mktemp -d)
trap 'rm -rf "$files"' EXIT
printf '%-16s %12s %12s\n' scenario 'first ms' 'after ms'
sed -n 's/^  Scenario(name: "\([^"]*\)"\(.*\)/\1 \2/p' Tests/BenchTests/Scenarios.swift |
  while read -r scenario rest; do
    picked "$scenario" || continue
    case $rest in *"slow: true"*) [ "$slow" = yes ] || continue ;; esac
    BENCH=$scenario PROPTASTIC_DIR=$files PROPTASTIC_CORPUS=$files/corpus \
      swift test --skip-build -c "$built" --filter BenchTests > "$files/said" 2>&1 < /dev/null || {
      cat "$files/said" >&2
      exit 1
    }
    line=$(sed -n 's/^bench: //p' "$files/said")
    # shellcheck disable=SC2086 # the line is three words
    [ -n "$line" ] && printf '%-16s %12s %12s\n' $line
  done
