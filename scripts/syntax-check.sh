#!/bin/sh
# swift-syntax's range in Package.swift is a promise only where it's tested, and its API differs
# from one major to the next. So this builds the package and runs the macros' tests against one
# version the range allows: its lowest, its highest released, or one named. And `dependant` checks
# that a package needing another swift-syntax in the range, as one with macros of its own does,
# resolves beside proptastic, and that one needing a version outside it still can't.
#
#   sh scripts/syntax-check.sh lowest|highest|X.Y.Z
#   sh scripts/syntax-check.sh dependant
#
# A package that depends on proptastic builds it without PROPTASTIC_STRICT, so its warnings are
# not errors here either: swift-syntax deprecates its API a major ahead of removing it. The strict
# build is `just ci`'s, at the version Package.resolved pins.
set -eu
unset PROPTASTIC_STRICT
range=$(sed -n 's/.*swift-syntax\.git", "\([0-9.]*\)"\.\.<"\([0-9.]*\)").*/\1 \2/p' Package.swift)
if [ -z "$range" ]; then
  echo "Package.swift gives swift-syntax no range, \"X.Y.Z\"..<\"X.Y.Z\"" >&2
  exit 1
fi
lowest=${range% *}
above=${range#* }

# The swift-syntax version $1/Package.resolved pins.
resolved() {
  sed -n '/"identity" : "swift-syntax"/,/"version"/ s/.*"version" : "\(.*\)".*/\1/p' \
    "$1/Package.resolved"
}

# Whether $1 is at least $2 and below $3.
within() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1)" = "$2" ] &&
    [ "$(printf '%s\n%s\n' "$1" "$3" | sort -V | head -n 1)" = "$1" ] && [ "$1" != "$3" ]
}

# Resolves the fixture with its swift-syntax requirement $1, and fails unless the outcome is $2:
# a version matching that pattern, or `refused`.
dependant() {
  sed "s/exact: \"0.0.0\"/$1/" Fixtures/Dependant/Package.swift > "$work/dependant/Package.swift"
  rm -rf "$work/dependant/.build" "$work/dependant/Package.resolved"
  if (cd "$work/dependant" && swift package resolve > "$work/resolve.txt" 2>&1); then
    got=$(resolved "$work/dependant")
  else
    got=refused
  fi
  case $got in
    $2) echo "swift-syntax $1 beside proptastic: $got" ;;
    *)
      echo "swift-syntax $1 beside proptastic gave $got, not $2:" >&2
      cat "$work/resolve.txt" >&2
      exit 1
      ;;
  esac
}

case ${1:-} in
  dependant)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    ln -s "$(pwd)" "$work/proptastic"
    cp -R Fixtures/Dependant "$work/dependant"
    # The soak's package (SK3): macros of its own on 600 or 601, which an exact 602.0.0 refused.
    dependant '"600.0.0"..<"602.0.0"' '601.*'
    dependant "exact: \"$lowest\"" "$lowest"
    # Below the range, so the check can fail.
    dependant '"509.0.0"..<"600.0.0"' refused
    exit 0
    ;;
  lowest) wanted=$lowest ;;
  highest) wanted=highest ;;
  [0-9]*.[0-9]*.[0-9]*) wanted=$1 ;;
  *)
    echo "usage: sh scripts/syntax-check.sh lowest|highest|X.Y.Z|dependant" >&2
    exit 2
    ;;
esac

# Package.resolved is put back as it was, so a run on a machine leaves the tree clean.
kept=$(mktemp)
cp Package.resolved "$kept"
trap 'cp "$kept" Package.resolved; rm -f "$kept"' EXIT
if [ "$wanted" = highest ]; then
  swift package update swift-syntax
else
  if ! within "$wanted" "$lowest" "$above"; then
    echo "swift-syntax $wanted is outside the range Package.swift gives, $lowest..<$above" >&2
    exit 1
  fi
  # Pinning a dependency needs one resolved first.
  swift package resolve
  swift package resolve swift-syntax --version "$wanted"
fi
version=$(resolved .)
if ! within "$version" "$lowest" "$above" || { [ "$wanted" != highest ] && [ "$version" != "$wanted" ]; }; then
  echo "SwiftPM resolved swift-syntax $version, not $wanted in $lowest..<$above" >&2
  exit 1
fi
echo "swift-syntax $version ($1 of $lowest..<$above)"
swift build --build-tests
swift test --skip-build --filter ProptasticMacrosTests
