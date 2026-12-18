#!/bin/sh
# Checks contract/v1.json, and the scripts pinned beside it, are the files contract/pin.json
# names: each one's SHA-256 is the pin's. The copies change only through scripts/pin-contract.sh,
# which writes them all.
set -eu
cd "$(dirname "$0")/.."
sum() {
  if command -v sha256sum > /dev/null; then
    sha256sum "$1" | cut -d ' ' -f 1
  else
    shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}
failed=0
# check FILE PINNED: the copy's SHA-256 is the pin's.
check() {
  if [ ! -f "$1" ] || [ "$(sum "$1")" != "$2" ]; then
    echo "$1 isn't the pinned file: the pin's SHA-256 is ${2:-missing}." >&2
    failed=1
  fi
}
check contract/v1.json "$(sed -n 's/^  "sha256": "\(.*\)",*$/\1/p' contract/pin.json)"
for script in contract.mjs docs-check.mjs; do
  check "contract/$script" "$(sed -n "s/^    \"$script\": \"\\(.*\\)\",*\$/\\1/p" contract/pin.json)"
done
if [ "$failed" -ne 0 ]; then
  echo "Pin it again with scripts/pin-contract.sh, never by hand." >&2
  exit 1
fi
commit=$(sed -n 's/^  "commit": "\(.*\)",$/\1/p' contract/pin.json)
echo "contract/v1.json and its scripts are the pinned files, proptastic at ${commit%"${commit#???????}"}"
