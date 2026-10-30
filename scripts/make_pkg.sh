#!/bin/zsh
# Wraps the exported (and, if release.sh was run with notarization set up, stapled) Pacer.app in a signed,
# notarized installer package: Builds/Pacer-<version>.pkg. Run scripts/release.sh first.
# Needs a "Developer ID Installer" certificate (Xcode > Settings > Accounts > Manage Certificates > + ).
set -e
cd "$(dirname "$0")/.."
PROFILE=${NOTARY_PROFILE:-pacer-notary}
APP=build/export/Pacer.app
[ -d "$APP" ] || { echo "Run scripts/release.sh first (no $APP)"; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")
OUT=${PKG_OUT:-Builds/Pacer-$VERSION-build$BUILD.pkg}
WORK=$(mktemp -d)
mkdir -p Builds "$(dirname "$OUT")"

# Stage the app and keep it from being "relocated" to some other copy on disk.
mkdir "$WORK/root" && ditto "$APP" "$WORK/root/Pacer.app"
pkgbuild --analyze --root "$WORK/root" "$WORK/components.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$WORK/components.plist"
pkgbuild --root "$WORK/root" --component-plist "$WORK/components.plist" \
  --identifier com.joshbrawley.pacer.pkg --version "$VERSION" --install-location /Applications \
  --scripts scripts/installer/scripts "$WORK/Pacer-component.pkg"

sed "s/VERSION/$VERSION/" scripts/installer/distribution.xml > "$WORK/distribution.xml"
IDENTITY=$(security find-identity -v | grep "Developer ID Installer" | head -1 | sed 's/.*"\(.*\)"/\1/')
SIGN=()
[ -n "$IDENTITY" ] && SIGN=(--sign "$IDENTITY")
productbuild --distribution "$WORK/distribution.xml" --resources scripts/installer/Resources \
  --package-path "$WORK" "${SIGN[@]}" "$OUT"
rm -rf "$WORK"

if [ -z "$IDENTITY" ]; then
  echo "Built $OUT UNSIGNED: no 'Developer ID Installer' certificate found. Other Macs will refuse it."
elif xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  xcrun notarytool submit "$OUT" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$OUT"
  echo "Notarized: $OUT"
else
  echo "Built signed $OUT but did not notarize (no notary profile '$PROFILE')."
fi
