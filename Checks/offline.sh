#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for test in wire ack destination restore; do
    cc -ISources/PadMIDI/include "Checks/$test.c" -framework CoreMIDI -framework CoreFoundation -o "$work/$test"
done
"$work/wire"
"$work/ack"
"$work/destination"
dd if=/dev/zero of="$work/test.spp" bs=2931 count=1 2>/dev/null
"$work/restore" "$work/test.spp" "$work/test.spp" "$work/test.spp" "$work/test.spp"
for test in Integrity Preferences PresetDialog; do
    swiftc "Sources/PocketPalette/$test.swift" "Checks/${test}Check.swift" -o "$work/$test"
    "$work/$test"
done
swiftc Sources/PocketPalette/LocalNames.swift Checks/names.swift -o "$work/names"
"$work/names"
