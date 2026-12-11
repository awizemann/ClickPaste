#!/usr/bin/env bash
#
# release.sh: build, sign, notarise and staple a ClickPaste.app you can hand to anyone.
#
#   1. xcodebuild archive          Release archive of the ClickPaste scheme
#   2. xcodebuild -exportArchive   re-signed with your Developer ID certificate
#   3. notarytool submit --wait    Apple checks the app (a few minutes)
#   4. stapler staple              the approval is attached, so it opens offline
#   5. zip                         build/release/ClickPaste-<version>.zip
#   6. generate_appcast            signs the zip for Sparkle and updates appcast.xml at the
#                                  repository root, the feed installed copies read
#
# Publishing is left to you, and the script prints the commands at the end: upload the zip as
# a GitHub release, then commit and push appcast.xml. Installed copies update only once both
# are done. Before each release:
#   - raise MARKETING_VERSION and CURRENT_PROJECT_VERSION in Config/Base.xcconfig (Sparkle
#     compares CURRENT_PROJECT_VERSION);
#   - write ReleaseNotes/<version>.md, in plain language for the people using the app. The
#     script refuses to run without it. The notes are put in the feed, so the update window
#     shows them, and the same file is used for the GitHub release.
#
# One-time setup:
#   - Config/Local.xcconfig with your DEVELOPMENT_TEAM (see Config/Local.example.xcconfig).
#   - A "Developer ID Application" certificate in your login keychain.
#   - Your Apple account added in Xcode > Settings > Accounts (Xcode makes the provisioning
#     profile the iCloud capability needs).
#   - The Sparkle update-signing key in your login keychain (service
#     "https://sparkle-project.org", account "clickpaste"). Its public half is SUPublicEDKey in
#     Config/Info.plist. If you lose the key, installed copies can never be updated again.
#     A fork must make its own key (generate_keys --account <name>), put its public half in
#     Config/Info.plist and set SPARKLE_ACCOUNT.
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
#   --skip-notarize   stop after the Developer ID signed app (for a quick local check);
#                     the update feed is not touched
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
OUT="$ROOT/build/release"
ARCHIVE="$OUT/ClickPaste.xcarchive"
EXPORT="$OUT/export"
APP="$EXPORT/ClickPaste.app"
SPARKLE_ACCOUNT="${SPARKLE_ACCOUNT:-clickpaste}"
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
BUILD="$(setting CURRENT_PROJECT_VERSION)"
say "ClickPaste $VERSION (build $BUILD)"

# Sparkle's tools come with the package; resolve it if this is a fresh checkout.
SPARKLE_BIN="$(setting BUILD_DIR)/../../SourcePackages/artifacts/sparkle/Sparkle/bin"
[[ -x "$SPARKLE_BIN/generate_appcast" ]] \
    || xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -resolvePackageDependencies >/dev/null 2>&1 || true
[[ -x "$SPARKLE_BIN/generate_appcast" ]] || fail "Sparkle's tools were not found at $SPARKLE_BIN"

if [[ "$NOTARIZE" -eq 1 ]]; then
    # The key in the keychain must be the one installed copies trust, or they would refuse
    # the update. Checked before anything is built.
    EMBEDDED_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' Config/Info.plist)"
    KEYCHAIN_KEY="$("$SPARKLE_BIN/generate_keys" --account "$SPARKLE_ACCOUNT" -p 2>/dev/null || true)"
    [[ -n "$KEYCHAIN_KEY" ]] || fail "no Sparkle key for account '$SPARKLE_ACCOUNT' in the keychain (see the header)"
    [[ "$KEYCHAIN_KEY" == "$EMBEDDED_KEY" ]] \
        || fail "the Sparkle key in the keychain does not match SUPublicEDKey in Config/Info.plist"
    NOTES="$ROOT/ReleaseNotes/$VERSION.md"
    [[ -s "$NOTES" ]] || fail "write the release notes first: ReleaseNotes/$VERSION.md is missing or empty"
    if [[ -f appcast.xml ]] && grep -q "<sparkle:version>$BUILD</sparkle:version>" appcast.xml; then
        fail "build $BUILD is already in appcast.xml; raise CURRENT_PROJECT_VERSION in Config/Base.xcconfig"
    fi
fi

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

if [[ "$NOTARIZE" -eq 1 ]]; then
    say "Sign the update and write appcast.xml"
    REPO="$(git remote get-url origin | sed -E 's#(git@github.com:|https://github.com/)##; s#\.git$##')"
    FEED="$OUT/feed"
    mkdir -p "$FEED"
    cp "$ZIP" "$FEED/"
    # A notes file named like the zip becomes that release's notes; --embed-release-notes
    # writes them into the feed itself, so the update window shows them with nothing else hosted.
    cp "$NOTES" "$FEED/ClickPaste-$VERSION.md"
    # Start from the published feed so earlier releases stay listed.
    [[ -f appcast.xml ]] && cp appcast.xml "$FEED/appcast.xml"
    # --maximum-versions 0: keep every earlier release in the feed (the default keeps three).
    "$SPARKLE_BIN/generate_appcast" --account "$SPARKLE_ACCOUNT" --maximum-versions 0 --embed-release-notes \
        --download-url-prefix "https://github.com/$REPO/releases/download/v$VERSION/" \
        --link "https://github.com/$REPO" \
        -o "$FEED/appcast.xml" "$FEED" >"$OUT/appcast.log" 2>&1 || fail "generate_appcast failed; see $OUT/appcast.log"
    grep -q "<sparkle:version>$BUILD</sparkle:version>" "$FEED/appcast.xml" \
        || fail "the new build is missing from the feed; see $OUT/appcast.log"
    grep -q 'sparkle:edSignature=' "$FEED/appcast.xml" || fail "the feed entry has no signature"
    # The newest release is the first item; its notes must be there.
    awk '/<item>/{n++} n==1' "$FEED/appcast.xml" | grep -q '<description' \
        || fail "the release notes are missing from the feed; see $OUT/appcast.log"
    cp "$FEED/appcast.xml" appcast.xml
    rm -rf "$FEED"

    printf '\nTo publish (installed copies update once both are done):\n'
    printf '  gh release create v%s "%s" --title "ClickPaste %s" --notes-file "%s"\n' "$VERSION" "$ZIP" "$VERSION" "$NOTES"
    printf '  git add appcast.xml && git commit -m "Publish ClickPaste %s update feed" && git push\n' "$VERSION"
fi
