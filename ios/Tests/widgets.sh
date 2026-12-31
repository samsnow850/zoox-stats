#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
xcrun swiftc ../WidgetShared/*.swift WidgetRendering.swift -o "$tmp/render"
"$tmp/render" "$@"
