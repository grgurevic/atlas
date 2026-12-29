#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx swiftc -swift-version 6 -target "$(uname -m)-apple-macos26.0" \
    Atlas/Models/{SummaryPreferences,PageSummaryResult,SummarySection,IslandChatMessage}.swift \
    Atlas/Engine/PageSummarizer.swift Tests/SummaryChecks.swift -o "$work/check"
"$work/check"
