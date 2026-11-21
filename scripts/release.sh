#!/bin/zsh
# Builds a Developer ID signed, notarized Pacer-<version> (<build>).dmg in ../../Builds/<version>/ (the Pacer/Builds folder) for download outside the App Store.
# One-time setup (needs an app-specific password from appleid.apple.com, so run it yourself):
#   xcrun notarytool store-credentials pacer-notary --apple-id <your Apple ID> --team-id KK8UJ36QK9
# Notarization is required: if the notary profile is missing or notarization fails, the script stops.
# Set SKIP_NOTARIZE=1 to build an unnotarized DMG on purpose.
set -e
cd "$(dirname "$0")/.."
PROFILE=${NOTARY_PROFILE:-pacer-notary}
ARCHIVE=build/Pacer.xcarchive
EXPORT=build/export

rm -rf "$ARCHIVE" "$EXPORT"
xcodebuild -scheme Pacer -configuration Release -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist ExportOptions.plist \
  -exportPath "$EXPORT" -allowProvisioningUpdates

APP="$EXPORT/Pacer.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")
OUT_DIR="../../Builds/$VERSION"
DMG="$OUT_DIR/Pacer-$VERSION ($BUILD).dmg"
mkdir -p "$OUT_DIR"

# Keep the debug symbols for this build so crash reports can be read later (scripts/symbolicate.sh).
DSYMS="$OUT_DIR/dSYMs/$BUILD"
rm -rf "$DSYMS" && mkdir -p "$DSYMS"
cp -R "$ARCHIVE/dSYMs/." "$DSYMS/"
echo "Saved dSYMs: $DSYMS"

NOTARIZED=no
if xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  ZIP=$(mktemp -d)/Pacer.zip
  ditto -c -k --keepParent "$APP" "$ZIP"
  SUBMIT=$(xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait 2>&1) || true
  echo "$SUBMIT"
  if ! echo "$SUBMIT" | grep -q "status: Accepted"; then
    echo "Notarization failed for $APP. No DMG was made. Check the log above (xcrun notarytool log <id> --keychain-profile $PROFILE)."
    exit 1
  fi
  xcrun stapler staple "$APP"
  NOTARIZED=yes
elif [ "${SKIP_NOTARIZE:-0}" != 1 ]; then
  echo "Cannot notarize: notary profile '$PROFILE' is missing or unusable (the notarytool check failed). No DMG was made."
  echo "Fix the profile (see the setup note at the top), or run again with SKIP_NOTARIZE=1 to build an unnotarized DMG on purpose."
  exit 1
fi

STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Pacer $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"

if [ "$NOTARIZED" = yes ]; then
  spctl -a -vv "$APP" 2>&1 | head -3
  echo "Notarized: $DMG"
else
  echo "Built $DMG but it is NOT notarized (no notary profile '$PROFILE'). Other Macs will warn about it. See the setup note at the top of this script."
fi
