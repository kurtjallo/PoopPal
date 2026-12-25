#!/bin/sh
# Writes doctor-review.md from the health rules in the app. With --check, it only compares, and fails if they differ.
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx swiftc -swift-version 6 -default-isolation MainActor -parse-as-library -o "$work/packet" \
	docs/launch/doctor-review.swift \
	PoopPal/Health/HealthRules.swift PoopPal/Health/HealthFacts.swift PoopPal/Health/ColorQuestion.swift \
	PoopPal/Health/LogResult.swift PoopPal/Model/LogEntry.swift PoopPal/Model/LocalDay.swift PoopPal/Design/DisplayNames.swift
"$work/packet" > "$work/packet.md"
if [ "${1:-}" = "--check" ]; then
	diff -u docs/launch/doctor-review.md "$work/packet.md" || {
		echo "The packet does not match the app. Run docs/launch/doctor-review.sh. A doctor must then review what changed." >&2
		exit 1
	}
else
	cp "$work/packet.md" docs/launch/doctor-review.md
fi
