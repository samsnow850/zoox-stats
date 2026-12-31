#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Documents"
xcrun swiftc "../Zoox Stats/Core/Models.swift" "../Zoox Stats/App/Persistence.swift" Storage.swift -o "$tmp/store"
for phase in create delete verify; do
    CFFIXED_USER_HOME="$tmp" HOME="$tmp" "$tmp/store" "$tmp" "$phase"
done
