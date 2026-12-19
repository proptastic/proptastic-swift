#!/bin/sh
# Whether X.Y.Z is ready to release, all at once: says so, or lists what isn't. RELEASING.md runs
# it before the release commit's pull request merges, and again before the tag.
#
#   scripts/release-check.sh X.Y.Z
#
#   - X.Y.Z has its changelog: the entries waiting in changes/, or its section in CHANGELOG.md
#   - X.Y.Z has its release notes, release-notes/X.Y.Z.md, and they keep their rules
#   - the contract's release rule: nothing in Swift's adoption is pending for X.Y.Z or earlier
#     (contract/contract.mjs, pinned beside the contract)
#   - the docs the contract asks of every edition hold as Swift's adoption says
#     (contract/docs-check.mjs, decision 184)
#   - no side of the docs site is still coming for Swift in X.Y.Z: proptastic's
#     docs/scripts/check-editions.mjs --release --edition swift, from proptastic main, the site
#     a reader of X.Y.Z reads
#
# It needs node, git with the tags (D5 reads the latest release), curl and tar. It writes nothing
# tracked.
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

# The notes the release publishes (RELEASING.md, "Release notes"): before the release commit, the
# file, which check --for has held to its rules; after, the notes as the release prints them.
if grep -q "^## $version " CHANGELOG.md 2> /dev/null; then
  sh scripts/changelog.sh notes "$version" > /dev/null 2> "$tmp/notes" ||
    problem "the release notes: $(tr '\n' ' ' < "$tmp/notes")"
elif [ ! -s "release-notes/$version.md" ]; then
  problem "the release notes: write release-notes/$version.md from scripts/changelog.sh preview $version (RELEASING.md, \"Release notes\")"
fi

node contract/contract.mjs release swift "$version" > /dev/null 2> "$tmp/contract" ||
  problem "the contract: $(tr '\n' ' ' < "$tmp/contract")"

node contract/docs-check.mjs swift > "$tmp/docs" 2>&1 ||
  problem "the docs: $(grep -e 'is implemented, but' -e 'no adoption entry' -e "don't hold" "$tmp/docs" | tr '\n' ' ')"

# The site's pages and its check, from proptastic main's tarball: a few megabytes, no history.
site=$tmp/proptastic
mkdir "$site"
if curl -fsSL https://codeload.github.com/proptastic/proptastic/tar.gz/refs/heads/main |
  tar -xzf - -C "$site" --strip-components=1; then
  node "$site/docs/scripts/check-editions.mjs" --release --edition swift --version "$version" \
    > "$tmp/site" 2>&1 || problem "the docs site: $(grep '^check-editions:' "$tmp/site" | tr '\n' ' ')"
  # A check that printed nothing checked nothing.
  grep -q '^check-editions: [0-9]* parts marked as coming' "$tmp/site" ||
    problem "the docs site: check-editions didn't say what's coming: $(head -c 300 "$tmp/site")"
else
  problem "the docs site: proptastic main couldn't be fetched to check it"
fi

if [ -s "$problems" ]; then
  echo "release-check: $version isn't ready:" >&2
  sed 's/^/  - /' "$problems" >&2
  exit 1
fi
echo "release-check: $version is ready."
