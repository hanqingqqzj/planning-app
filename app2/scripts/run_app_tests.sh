#!/usr/bin/env bash
set -euo pipefail

PROJECT_GLOB="${1:-*.xcodeproj}"
SCHEME="${2:-PlannerApp}"

if [ -f "project.yml" ]; then
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "project.yml found but xcodegen is not installed."
    exit 1
  fi
  echo "Generating Xcode project from project.yml"
  xcodegen generate --spec project.yml
fi

if ! compgen -G "$PROJECT_GLOB" > /dev/null; then
  echo "No .xcodeproj found; skipping xcodebuild test."
  exit 0
fi

PROJECT=$(ls -1d $PROJECT_GLOB | head -n 1)

SIMULATOR_ID=$(xcrun simctl list devices available 2>/dev/null | \
  grep -E "iPhone .*\((Shutdown|Booted)\)" | \
  head -n 1 | \
  sed -E 's/.*\(([0-9A-F-]+)\) \((Shutdown|Booted)\).*/\1/' || true)

if [ -z "$SIMULATOR_ID" ]; then
  echo "No available iOS Simulator runtime/device; skipping xcodebuild test."
  exit 0
fi

DESTINATION="platform=iOS Simulator,id=$SIMULATOR_ID"
echo "Running xcodebuild test on destination: $DESTINATION"
xcodebuild test \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "$DESTINATION"
