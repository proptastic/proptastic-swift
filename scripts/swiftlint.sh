#!/bin/sh
# Fetches SwiftLint, pinned by version and checksum, into a directory, and prints the path of
# the binary: SwiftLint isn't part of the Swift toolchain, and an unpinned download could change
# under the build. The pinned builds are Linux's, which CI runs on; elsewhere it's the SwiftLint
# installed.
#
#   swiftlint=$(sh scripts/swiftlint.sh .build/tools)
set -eu
version=0.65.1
if [ "$(uname -s)" != Linux ]; then
  command -v swiftlint || {
    echo "swiftlint.sh: install SwiftLint, such as with brew install swiftlint" >&2
    exit 1
  }
  exit 0
fi
dir=${1:-.build/tools}
case "$(uname -m)" in
  x86_64) arch=amd64; sum=caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d ;;
  aarch64 | arm64) arch=arm64; sum=9ffa52f478e6d8eb485d37d14715ffac90abc81c58f3370d598bf75be05605f8 ;;
  *) echo "swiftlint.sh: no SwiftLint pinned for $(uname -m)" >&2; exit 1 ;;
esac
binary=$dir/swiftlint-$version-$arch/swiftlint
if [ ! -x "$binary" ]; then
  mkdir -p "$dir/swiftlint-$version-$arch"
  zip=$dir/swiftlint-$version-$arch.zip
  curl -fsSL -o "$zip" \
    "https://github.com/realm/SwiftLint/releases/download/$version/swiftlint_linux_$arch.zip"
  echo "$sum  $zip" | sha256sum -c - > /dev/null
  unzip -q -o "$zip" -d "$dir/swiftlint-$version-$arch"
  rm "$zip"
fi
echo "$binary"
