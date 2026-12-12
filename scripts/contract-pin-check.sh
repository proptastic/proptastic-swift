#!/bin/sh
# Checks contract/v1.json is the file contract/pin.json names: its SHA-256 is the pin's. The copy
# changes only through scripts/pin-contract.sh, which writes both.
set -eu
cd "$(dirname "$0")/.."
if command -v sha256sum > /dev/null; then
  sum=$(sha256sum contract/v1.json | cut -d ' ' -f 1)
else
  sum=$(shasum -a 256 contract/v1.json | cut -d ' ' -f 1)
fi
pinned=$(sed -n 's/^  "sha256": "\(.*\)"$/\1/p' contract/pin.json)
if [ "$sum" != "$pinned" ]; then
  echo "contract/v1.json isn't the pinned file: its SHA-256 is $sum, the pin's $pinned." >&2
  echo "Pin it again with scripts/pin-contract.sh, never by hand." >&2
  exit 1
fi
commit=$(sed -n 's/^  "commit": "\(.*\)",$/\1/p' contract/pin.json)
echo "contract/v1.json is the pinned file, proptastic at ${commit%"${commit#???????}"}"
