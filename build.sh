#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
build_dir="$PWD/build"
app="$build_dir/StretchBar.app"

mkdir -p "$build_dir"
staging="$(mktemp -d "$build_dir/.staging.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

bundle="$staging/StretchBar.app"
iconset="$staging/StretchBar.iconset"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$build_dir/module-cache" "$iconset"
cp Info.plist "$bundle/Contents/Info.plist"

for size in 16 32 128 256 512; do
    sips -z "$size" "$size" AppIcon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" AppIcon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$bundle/Contents/Resources/StretchBar.icns"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
    xcrun swiftc -parse-as-library -swift-version 6 -Osize \
        -sdk "$sdk" -target "${arch}-apple-macosx13.0" \
        -module-cache-path "$build_dir/module-cache" \
        Sources/StretchBar.swift -o "$staging/StretchBar-$arch"
done

xcrun lipo -create "$staging/StretchBar-arm64" "$staging/StretchBar-x86_64" \
    -output "$bundle/Contents/MacOS/StretchBar"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
ditto "$bundle" "$app"

echo "$app"
