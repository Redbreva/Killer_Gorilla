#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Killer_Gorilla/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${KILLER_GORILLA_BUILD_DIR:-$HOME/Developer/Builds/Killer_Gorilla}/.build" "$@"
