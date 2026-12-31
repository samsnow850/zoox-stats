#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Zoox Stats"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp ../../ZooxSecrets.swift.example "$tmp/ZooxSecrets.swift"
xcrun swiftc "$tmp/ZooxSecrets.swift" Core/{JSON,ZooxConfig}.swift Screens/SignInPage.swift ../Tests/SignInLayout.swift -o "$tmp/layout"
"$tmp/layout"
