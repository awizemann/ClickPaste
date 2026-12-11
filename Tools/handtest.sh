#!/bin/zsh
# Builds ClickPaste, starts it on a scratch library and runs the scripted hand test against a
# scratch TextEdit document. Takes about a minute; do not touch the Mac while it runs.
# Requires: the Accessibility permission for the terminal you run this from, TextEdit not
# already open, and ClickPaste not already running.
set -uo pipefail
cd "$(dirname "$0")/.."

if pgrep -xq ClickPaste; then echo "Quit ClickPaste first (two copies would both answer the click)."; exit 2; fi
if pgrep -xq TextEdit; then echo "Quit TextEdit first (the test opens and closes it)."; exit 2; fi

WORK="$(mktemp -d -t clickpaste-handtest)"
DOMAIN="com.wizemann.ClickPaste"
APP_PID=""
cleanup() {
  [[ -n "$APP_PID" ]] && kill "$APP_PID" 2>/dev/null
  pkill -x TextEdit 2>/dev/null
  # Put the app's saved settings back exactly as they were.
  defaults delete "$DOMAIN" 2>/dev/null
  [[ -s "$WORK/defaults.plist" ]] && defaults import "$DOMAIN" "$WORK/defaults.plist"
  rm -rf "$WORK"
}
trap cleanup EXIT

defaults export "$DOMAIN" "$WORK/defaults.plist" 2>/dev/null
defaults delete "$DOMAIN" 2>/dev/null

echo "Building…"
xcodegen generate --quiet || exit 1
xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -destination 'platform=macOS' \
  -derivedDataPath "$WORK/dd" build -quiet || exit 1
swiftc -O -o "$WORK/handtest" Tools/HandTest/main.swift || exit 1

mkdir -p "$WORK/library/Alpha"
printf 'first entry' > "$WORK/library/Alpha/One.txt"
printf 'ssh {{user}}@{{host:example.com}}' > "$WORK/library/Alpha/Two.txt"
: > "$WORK/target.txt"

"$WORK/dd/Build/Products/Debug/ClickPaste.app/Contents/MacOS/ClickPaste" -LibraryPath "$WORK/library" >/dev/null 2>&1 &
APP_PID=$!
sleep 3

"$WORK/handtest" "$APP_PID" "$WORK/target.txt" "$WORK/library"
