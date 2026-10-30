#!/bin/zsh
# Builds a Developer ID signed, notarized Pacer-<version>.dmg in Builds/ for download outside the App Store.
# One-time setup (needs an app-specific password from appleid.apple.com, so run it yourself):
#   xcrun notarytool store-credentials pacer-notary --apple-id <your Apple ID> --team-id KK8UJ36QK9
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
DMG="Builds/Pacer-$VERSION-build$BUILD.dmg"
mkdir -p Builds

NOTARIZED=no
if xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  ZIP=$(mktemp -d)/Pacer.zip
  ditto -c -k --keepParent "$APP" "$ZIP"
  xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$APP"
  NOTARIZED=yes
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
