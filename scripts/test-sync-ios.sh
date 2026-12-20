#!/bin/bash
# Xcode's multi-product package scheme includes the AppKit executable. Run the
# same Sync sources and tests under an iOS-only package with the same dependencies.
set -eu
cd "$(dirname "$0")/.."
test -n "$SIMULATOR_UDID"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Sources" "$work/Tests"
cp -R Sources/TaskovskySync Sources/TaskovskyDomain Sources/TaskovskyWorkspace "$work/Sources/"
cp -R Tests/TaskovskySyncTests "$work/Tests/"
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "TaskovskySync",
    platforms: [.iOS(.v17)],
    products: [.library(name: "TaskovskySync", targets: ["TaskovskySync"])],
    targets: [
        .target(name: "TaskovskyDomain"),
        .target(name: "TaskovskyWorkspace", dependencies: ["TaskovskyDomain"]),
        .target(name: "TaskovskySync", dependencies: ["TaskovskyDomain", "TaskovskyWorkspace"],
                resources: [.copy("ListIcons")]),
        .testTarget(name: "TaskovskySyncTests", dependencies: ["TaskovskySync"], resources: [.copy("Fixtures")])
    ],
    swiftLanguageModes: [.v5]
)
SWIFT
cd "$work"
xcodebuild test -scheme TaskovskySync -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
    -derivedDataPath "$work/DerivedData"
