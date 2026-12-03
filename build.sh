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
python3 - "$iconset" "$bundle/Contents/Resources/StretchBar.icns" <<'PY'
from pathlib import Path
from struct import pack
import sys

iconset, output = map(Path, sys.argv[1:])
representations = {
    b"icp4": "16x16", b"ic11": "16x16@2x",
    b"icp5": "32x32", b"ic12": "32x32@2x",
    b"ic07": "128x128", b"ic13": "128x128@2x",
    b"ic08": "256x256", b"ic14": "256x256@2x",
    b"ic09": "512x512", b"ic10": "512x512@2x",
}

# ICNS stores each PNG as a typed chunk with a big-endian size including its header.
chunks = []
for kind, size in representations.items():
    png = (iconset / f"icon_{size}.png").read_bytes()
    chunks.append(pack(">4sI", kind, len(png) + 8) + png)

data = b"".join(chunks)
output.write_bytes(pack(">4sI", b"icns", len(data) + 8) + data)
PY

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
codesign --verify --strict "$app"

echo "$app"
