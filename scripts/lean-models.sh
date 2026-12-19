#!/bin/sh
# The docs' Lean models, docs/models/lean, built for the API reference's `lean(…)` example, which
# `just docs` runs: under CI a model that isn't built fails its property, so CI builds them here.
# The Lean their lean-toolchain names is fetched into the folder given, refused unless its SHA-256
# is the one pinned for this system, and used for the build alone: it isn't left on the PATH, so
# the pages that build a copy of their own where Lake is installed stay as they were.
#
#   sh scripts/lean-models.sh "$RUNNER_TEMP/lean"
set -eu
cd "$(dirname "$0")/.."

version=4.36.0
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)
    platform=linux
    sha256=2b7ab1ed8b92d2e6abfaf41344823b510064dbc9c0260cac73eb496ab2dea6eb
    ;;
  Darwin-arm64)
    platform=darwin_aarch64
    sha256=49acada8749ad1343eff1224a3d2510ac61ed53363d37b5e738e8c587e7deabd
    ;;
  *)
    echo "lean-models.sh: no Lean $version is pinned for $(uname -s) $(uname -m)" >&2
    exit 1
    ;;
esac
directory=${1:?usage: sh scripts/lean-models.sh <directory>}
project=docs/models/lean
if [ "$(cat "$project/lean-toolchain")" != "leanprover/lean4:v$version" ]; then
  echo "lean-models.sh: $project/lean-toolchain isn't v$version: pin its version and checksums here" >&2
  exit 1
fi

archive="$directory/lean-$version-$platform.tar.zst"
mkdir -p "$directory"
if [ ! -f "$archive" ]; then
  curl -fsSL -o "$archive.part" \
    "https://github.com/leanprover/lean4/releases/download/v$version/lean-$version-$platform.tar.zst"
  mv "$archive.part" "$archive"
fi
if command -v sha256sum > /dev/null; then
  sum=$(sha256sum "$archive" | cut -d ' ' -f 1)
else
  sum=$(shasum -a 256 "$archive" | cut -d ' ' -f 1)
fi
if [ "$sum" != "$sha256" ]; then
  echo "lean-models.sh: $archive isn't Lean $version: its sha256 isn't $sha256" >&2
  rm -f "$archive"
  exit 1
fi
lean="$(cd "$directory" && pwd)/lean-$version"
rm -rf "$lean"
mkdir -p "$lean"
zstd -dc "$archive" | tar -xf - -C "$lean" --strip-components=1
(cd "$project" && PATH="$lean/bin:$PATH" lake build)
