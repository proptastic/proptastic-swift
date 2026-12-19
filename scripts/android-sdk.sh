#!/bin/sh
# Swift's Android SDK and the Android NDK it builds with, for CI's `android` job: the SDK of the
# toolchain CI's newest image is, 6.3.3, and NDK r27d, each refused unless its checksum is the
# pinned one, installed into the folder given. The Swift Package Index builds for Android as
# `swift build --swift-sdk aarch64-unknown-linux-android28` does with them.
#
#   sh scripts/android-sdk.sh "$RUNNER_TEMP/android"
#   swift build --swift-sdks-path "$RUNNER_TEMP/android/sdks" \
#     --swift-sdk aarch64-unknown-linux-android28
set -eu

swift=6.3.3
sdk_sha256=d160cc3206dd1886dae3fef2337af5e25ec034692cd0ec225721c56cc69da7f5
ndk=r27d
ndk_sha256=601246087a682d1944e1e16dd85bc6e49560fe8b6d61255be2829178c8ed15d9
directory=${1:?usage: sh scripts/android-sdk.sh <directory>}
bundle="swift-$swift-RELEASE_android.artifactbundle"

mkdir -p "$directory"
if [ ! -d "$directory/android-ndk-$ndk" ]; then
  zip="$directory/ndk.zip"
  curl -fsSL -o "$zip" "https://dl.google.com/android/repository/android-ndk-$ndk-linux.zip"
  if ! echo "$ndk_sha256  $zip" | sha256sum -c - > /dev/null 2>&1; then
    echo "android-sdk.sh: $zip isn't NDK $ndk: its sha256 isn't $ndk_sha256" >&2
    rm -f "$zip"
    exit 1
  fi
  unzip -q "$zip" -d "$directory"
  rm "$zip"
fi
if [ ! -d "$directory/sdks/$bundle" ]; then
  swift sdk install --swift-sdks-path "$directory/sdks" --checksum "$sdk_sha256" \
    "https://download.swift.org/swift-$swift-release/android-sdk/swift-$swift-RELEASE/$bundle.tar.gz"
fi
# The SDK links the NDK's sysroot into itself.
ANDROID_NDK_HOME="$directory/android-ndk-$ndk" \
  bash "$directory/sdks/$bundle/swift-android/scripts/setup-android-sdk.sh"
