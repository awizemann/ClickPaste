#!/usr/bin/env bash
#
# release.sh: build, sign, notarise and staple a ClickPaste.app you can hand to anyone.
#
#   1. xcodebuild archive          Release archive of the ClickPaste scheme
#   2. xcodebuild -exportArchive   re-signed with your Developer ID certificate
#   3. notarytool submit --wait    Apple checks the app (a few minutes)
#   4. stapler staple              the approval is attached, so it opens offline
#   5. zip                         build/release/ClickPaste-<version>.zip
#
# One-time setup:
#   - Config/Local.xcconfig with your DEVELOPMENT_TEAM (see Config/Local.example.xcconfig).
#   - A "Developer ID Application" certificate in your login keychain.
#   - Your Apple account added in Xcode > Settings > Accounts (Xcode makes the provisioning
#     profile the iCloud capability needs).
#   - A notarytool keychain profile, made once, outside this script:
#       xcrun notarytool store-credentials "<profile-name>" \
#           --key /path/to/AuthKey_XXXX.p8 --key-id <KEY_ID> --issuer <ISSUER_ID>
#
# Run:
#   NOTARY_PROFILE=<profile-name> Tools/release.sh
#
# No key, password or team id is written in this file or printed by it.
#
# Options:
#   --skip-notarize   stop after the Developer ID signed app (for a quick local check)
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
OUT="$ROOT/build/release"
ARCHIVE="$OUT/ClickPaste.xcarchive"
EXPORT="$OUT/export"
APP="$EXPORT/ClickPaste.app"
NOTARIZE=1
[[ "${1:-}" == "--skip-notarize" ]] && NOTARIZE=0

say()  { printf '==> %s\n' "$*"; }
fail() { printf 'release: %s\n' "$*" >&2; exit 1; }

cd "$ROOT"
command -v xcodegen >/dev/null || fail "xcodegen not found (brew install xcodegen)"
[[ -f Config/Local.xcconfig ]] || fail "Config/Local.xcconfig is missing; copy Config/Local.example.xcconfig and set your team"
security find-identity -v -p codesigning | grep -q "Developer ID Application" \
    || fail "no Developer ID Application certificate in the keychain"
if [[ "$NOTARIZE" -eq 1 ]]; then
    [[ -n "${NOTARY_PROFILE:-}" ]] || fail "set NOTARY_PROFILE to your notarytool keychain profile name (see the header)"
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
        || fail "notarytool profile '$NOTARY_PROFILE' does not work"
fi

xcodegen generate >/dev/null

setting() {
    xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -configuration Release -showBuildSettings 2>/dev/null \
        | awk -F' = ' -v k=" $1 = " 'index($0, k){print $2; exit}'
}
TEAM="$(setting DEVELOPMENT_TEAM)"
VERSION="$(setting MARKETING_VERSION)"
[[ -n "$TEAM" ]] || fail "DEVELOPMENT_TEAM is empty; set it in Config/Local.xcconfig"
[[ "$(setting ENABLE_HARDENED_RUNTIME)" == "YES" ]] || fail "hardened runtime must be on for notarisation"
say "ClickPaste $VERSION"

rm -rf "$OUT"
mkdir -p "$OUT"

say "Archive"
xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -configuration Release \
    -archivePath "$ARCHIVE" -allowProvisioningUpdates archive >"$OUT/archive.log" 2>&1 \
    || fail "archive failed; see $OUT/archive.log"

# Written at run time so the team id never lands in a tracked file.
cat >"$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>teamID</key><string>$TEAM</string>
    <key>signingStyle</key><string>automatic</string>
    <key>iCloudContainerEnvironment</key><string>Production</string>
    <key>destination</key><string>export</string>
</dict>
</plist>
EOF

say "Export with Developer ID"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
    -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates >"$OUT/export.log" 2>&1 \
    || fail "export failed; see $OUT/export.log"
[[ -d "$APP" ]] || fail "no app at $APP"
codesign --verify --deep --strict "$APP" || fail "the exported app's signature does not verify"
# Read into a variable first: with pipefail, grep -q closing the pipe early would look like a failure.
SIGNATURE="$(codesign -dvv "$APP" 2>&1)"
grep -q "Authority=Developer ID Application" <<<"$SIGNATURE" \
    || fail "the exported app is not signed with a Developer ID certificate"

ZIP="$OUT/ClickPaste-$VERSION.zip"
if [[ "$NOTARIZE" -eq 1 ]]; then
    say "Notarise (this waits for Apple)"
    ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
    xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait \
        >"$OUT/notarize.log" 2>&1 || fail "notarisation failed; see $OUT/notarize.log"
    grep -q "status: Accepted" "$OUT/notarize.log" || fail "Apple did not accept the app; see $OUT/notarize.log"
    rm -f "$OUT/notarize.zip"

    say "Staple and check"
    xcrun stapler staple "$APP" >/dev/null
    xcrun stapler validate "$APP" >/dev/null
    spctl --assess --type execute "$APP" || fail "Gatekeeper does not accept the app"
fi

ditto -c -k --keepParent "$APP" "$ZIP"
rm -f "$OUT/ExportOptions.plist"
say "Done: $APP"
say "      $ZIP"
