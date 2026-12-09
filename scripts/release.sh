#!/bin/zsh
# Builds RO.app signed with Developer ID, notarizes and staples it, then zips it.
#
# Signing: Xcode's account for team 2JQQ4S3FLN (Rummeyer Consulting GmbH) is
# used with -allowProvisioningUpdates; Xcode signs with a cloud-managed
# Developer ID certificate, no local certificate needed.
#
# Notarizing needs, once, a notarytool profile in the keychain (in Terminal):
#   xcrun notarytool store-credentials RO-notary --apple-id <id> --team-id 2JQQ4S3FLN
# (with an app-specific password from account.apple.com).
#
# Usage: scripts/release.sh [notary-profile]   (default profile: RO-notary)
set -euo pipefail

TEAM_ID=2JQQ4S3FLN
PROFILE="${1:-RO-notary}"
ROOT="${0:A:h:h}"
OUT="$ROOT/build/release"
ARCHIVE="$OUT/RO.xcarchive"

cd "$ROOT"
echo "== Tests"
(cd ROCore && swift test)

rm -rf "$OUT"
mkdir -p "$OUT"

echo "== Archive"
xcodebuild -project RO.xcodeproj -scheme RO -configuration Release \
  -archivePath "$ARCHIVE" archive ENABLE_HARDENED_RUNTIME=YES

echo "== Export"
cat > "$OUT/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/export.plist" -exportPath "$OUT" \
  -allowProvisioningUpdates

APP="$OUT/RO.app"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
ZIP="$OUT/RO-$VERSION.zip"

echo "== Notarize"
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose "$APP"

ditto -c -k --keepParent "$APP" "$ZIP"
rm "$OUT/notarize.zip"
echo "== Done: $ZIP"
