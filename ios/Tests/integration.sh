#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Zoox Stats"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp ../../ZooxSecrets.swift.example "$tmp/ZooxSecrets.swift"
sources=()
for source in Core/*.swift; do
    if [[ "$source" != Core/ZooxSecrets.swift ]]; then sources+=("$source"); fi
done
xcrun swiftc "$tmp/ZooxSecrets.swift" "${sources[@]}" App/RideStore.swift App/LiveRide.swift ../Tests/LiveTracking.swift Screens/MapLayerData.swift Features/Exporter.swift ../WidgetShared/{WidgetData,WidgetDesign}.swift ../Tests/Integration.swift -o "$tmp/check"
for zone in America/Los_Angeles America/New_York; do
    TMPDIR="$tmp/" TZ="$zone" "$tmp/check"
done
