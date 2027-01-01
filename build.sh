#!/bin/bash
# Builds build.noindex/NightShield.app next to this script. Spotlight skips .noindex folders, so a build never shows up as a second app.
# Optional: BUNDLE_ID and OUT for a side-by-side test build.
set -euo pipefail
cd "$(dirname "$0")"
OUT="${OUT:-build.noindex/NightShield.app}"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp Info.plist "$OUT/Contents/Info.plist"
cp AppIcon.icns LICENSE THIRD-PARTY-NOTICES.md "$OUT/Contents/Resources/"
if [ -n "${BUNDLE_ID:-}" ]; then plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$OUT/Contents/Info.plist"; fi
swiftc -O -parse-as-library -target arm64-apple-macosx13.0 -o "$OUT/Contents/MacOS/NightShield" NightShield.swift
codesign --force --sign - "$OUT"
codesign --verify --strict "$OUT"
echo "Built $OUT"
