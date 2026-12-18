#!/bin/sh
# Whether X.Y.Z is ready to release, all at once: says so, or lists what isn't. RELEASING.md runs
# it before the release commit's pull request merges, and again before the tag.
#
#   scripts/release-check.sh X.Y.Z
#
#   - X.Y.Z has its changelog: the entries waiting in changes/, or its section in CHANGELOG.md
#   - the contract's release rule: nothing in Swift's adoption is pending for X.Y.Z or earlier
#     (contract/contract.mjs, pinned beside the contract)
#   - the docs the contract asks of every edition hold as Swift's adoption says
#     (contract/docs-check.mjs, decision 184)
#   - no side of the docs site is still coming for Swift in X.Y.Z: proptastic's
#     docs/scripts/check-editions.mjs --release --edition swift, from proptastic main, the site
#     a reader of X.Y.Z reads
#
# It needs node and git, and the tags (D5 reads the latest release). It writes nothing tracked.
set -eu
cd "$(dirname "$0")/.."

[ "$#" -eq 1 ] || { sed -n '5s/^# *//p' "$0" >&2 && exit 2; }
version=$1
printf '%s\n' "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' ||
  { echo "release-check: '$version' isn't a version, X.Y.Z" >&2 && exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
problems=$tmp/problems
: > "$problems"
problem() {
  printf '%s\n' "$*" >> "$problems"
}

sh scripts/changelog.sh check --for "$version" 2> "$tmp/changelog" ||
  problem "the changelog: $(tr '\n' ' ' < "$tmp/changelog")"

node contract/contract.mjs release swift "$version" > /dev/null 2> "$tmp/contract" ||
  problem "the contract: $(tr '\n' ' ' < "$tmp/contract")"

node contract/docs-check.mjs swift > /dev/null 2> "$tmp/docs" ||
  problem "the docs: $(tr '\n' ' ' < "$tmp/docs")"

# The site's pages and its check, and nothing else of proptastic.
site=$tmp/proptastic
if git clone --quiet --depth 1 --filter=blob:none --sparse https://github.com/proptastic/proptastic.git "$site" &&
  git -C "$site" sparse-checkout set --no-cone /contract/ /docs/scripts/ /docs/src/editions.mjs /docs/src/content/; then
  node "$site/docs/scripts/check-editions.mjs" --release --edition swift --version "$version" \
    > "$tmp/site" 2>&1 || problem "the docs site: $(grep '^check-editions:' "$tmp/site" | tr '\n' ' ')"
else
  problem "the docs site: proptastic couldn't be fetched to check it"
fi

if [ -s "$problems" ]; then
  echo "release-check: $version isn't ready:" >&2
  sed 's/^/  - /' "$problems" >&2
  exit 1
fi
echo "release-check: $version is ready."
