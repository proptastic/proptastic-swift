#!/bin/sh
# Builds the API reference as DocC builds it and the Swift Package Index publishes it (.spi.yml):
# each library product's, its catalog and every doc comment, with warnings as errors, so a link
# that doesn't resolve fails here rather than on the index after a release (the contract's D6).
#
#   sh scripts/reference.sh
#
# Then each page is read as a person reads it: a decision or a difference of proptastic's contract
# cited by its number, `(decision 120)`, is an error, as no reader can look it up. Say what was
# decided instead; the number belongs in a comment on code the reference doesn't show.
set -eu
cd "$(dirname "$0")/.."

set -- Proptastic ProptasticMacros ProptasticSync ProptasticModels ProptasticIdentifiers \
  ProptasticSerials ProptasticPaths ProptasticInternet
targets=
for target in "$@"; do
  targets="$targets --target $target"
done
# shellcheck disable=SC2086 # one word an option
swift package generate-documentation --warnings-as-errors $targets

cited=
for target in "$@"; do
  pages=$(find .build/plugins/Swift-DocC/outputs -type d -name "$target.doccarchive" | head -1)
  if [ -z "$pages" ]; then
    echo "reference: DocC wrote no pages for $target" >&2
    exit 2
  fi
  found=$(grep -rohE '.{0,60}([Dd]ecisions? [0-9]+|\([EJRS][0-9]{1,2}[,)]|, [EJRS][0-9]{1,2}\)).{0,20}' \
    --include='*.json' "$pages/data" | sort -u || true)
  if [ -n "$found" ]; then
    cited="$cited$target:
$found
"
  fi
done
if [ -n "$cited" ]; then
  echo "reference: these pages cite proptastic's contract by number, which no reader can look up:" >&2
  printf '%s' "$cited" >&2
  exit 1
fi
