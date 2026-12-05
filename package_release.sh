#!/bin/zsh
# Builds Killer Gorilla.app and packages it for a GitHub release:
#   ~/Developer/Builds/Killer_Gorilla/dist/Killer-Gorilla-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS-v<version>.txt
# Usage: ./package_release.sh 1.1
# Outside iCloud Drive (KILLER_GORILLA_BUILD_DIR to change it), as bundle_app.sh builds.
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.1}"
NAME="Killer-Gorilla-v${VERSION}-macOS-arm64"
BUILD_DIR="${KILLER_GORILLA_BUILD_DIR:-$HOME/Developer/Builds/Killer_Gorilla}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/Killer Gorilla.app"

./bundle_app.sh

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

(cd "$BUILD_DIR" && ditto -c -k --norsrc --keepParent "Killer Gorilla.app" "$DIST/${NAME}.zip")

STAGE="$(mktemp -d)"
ditto --norsrc --noextattr "$APP" "$STAGE/Killer Gorilla.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Killer Gorilla ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
