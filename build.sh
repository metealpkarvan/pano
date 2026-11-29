#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
app="$PWD/.build/Pano.app"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

for arch in arm64 x86_64; do
    swiftc -swift-version 5 -target "$arch-apple-macos14.0" -O \
        -o "$scratch/Pano-$arch" Sources/*.swift
done

mkdir -p "$scratch/Pano.app/Contents/MacOS" "$scratch/Pano.app/Contents/Resources" "$scratch/Pano.iconset"
swift make-icon.swift "$scratch/Pano.iconset"
iconutil -c icns "$scratch/Pano.iconset" -o "$scratch/Pano.app/Contents/Resources/Pano.icns"
cp Info.plist "$scratch/Pano.app/Contents/Info.plist"
lipo -create "$scratch"/Pano-{arm64,x86_64} -output "$scratch/Pano.app/Contents/MacOS/Pano"
codesign --force --sign - "$scratch/Pano.app"

mkdir -p "$(dirname "$app")"
ditto "$scratch/Pano.app" "$app"
printf '%s\n' "$app"
