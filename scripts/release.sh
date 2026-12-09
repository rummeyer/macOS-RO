#!/bin/zsh
# Builds, signs (Developer ID), notarizes and staples RO.app, then zips it.
#
# Needs, once:
#   - a "Developer ID Application" certificate in the login keychain
#   - a notarytool profile:
#       xcrun notarytool store-credentials RO-notary --apple-id <id> --team-id <TEAM> --password <app-specific>
#
# Usage: TEAM_ID=ABCDE12345 scripts/release.sh [notary-profile]   (default profile: RO-notary)
set -euo pipefail

: "${TEAM_ID:?set TEAM_ID to your Apple developer team ID}"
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
  -archivePath "$ARCHIVE" archive \
  DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS="--timestamp"

echo "== Export"
cat > "$OUT/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>manual</string>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/export.plist" -exportPath "$OUT"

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
