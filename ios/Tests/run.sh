#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Zoox Stats"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp ../../ZooxSecrets.swift.example "$tmp/ZooxSecrets.swift"
xcrun swiftc "$tmp/ZooxSecrets.swift" Core/{Models,StatsSnapshot,RidePeriod,Format,CountUp,JSON,Parse,Stats,Selectors,TripHistory,ChartPoint,Insights,ZooxFare,PlaceNicknames,HomeData,Fleet,ZooxZone,ServiceAreaData,PathWalker,RoutePlanner,ArrivalClues,LiveTrip,LivePlan,Import,ZooxClient,ZooxConfig}.swift ../Tests/TripHistoryTests.swift -o "$tmp/check"
TZ=America/New_York "$tmp/check"
TZ=America/Los_Angeles "$tmp/check"
