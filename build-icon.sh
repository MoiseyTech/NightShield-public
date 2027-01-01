#!/bin/bash
# Redraws AppIcon.icns. Only needed after changing the logo.
set -euo pipefail
cd "$(dirname "$0")"
TMP="$(mktemp -d)"
mkdir "$TMP/AppIcon.iconset"
{ echo 'import SwiftUI'; sed -n '/^struct SettingSun: Shape/,/^}/p;/^struct Horizon: Shape/,/^}/p' NightShield.swift; cat make-icon.swift; } > "$TMP/icon.swift"
swiftc -parse-as-library -o "$TMP/icon" "$TMP/icon.swift"
"$TMP/icon" "$TMP/AppIcon.iconset"
iconutil -c icns -o AppIcon.icns "$TMP/AppIcon.iconset"
