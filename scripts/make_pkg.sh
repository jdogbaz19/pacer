#!/bin/zsh
# Wraps the exported (and, if release.sh was run with notarization set up, stapled) Pacer.app in a signed,
# notarized installer package: ../../Builds/<version>/Pacer-<version> (<build>).pkg. Run scripts/release.sh first.
# Needs a "Developer ID Installer" certificate (Xcode > Settings > Accounts > Manage Certificates > + ).
set -e
cd "$(dirname "$0")/.."
PROFILE=${NOTARY_PROFILE:-pacer-notary}
APP=build/export/Pacer.app
[ -d "$APP" ] || { echo "Run scripts/release.sh first (no $APP)"; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")
OUT=${PKG_OUT:-../../Builds/$VERSION/Pacer-$VERSION ($BUILD).pkg}
WORK=$(mktemp -d)
mkdir -p "$(dirname "$OUT")"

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
  echo "Not copying to Dropbox: the package must be signed and notarized first."
  exit 1
elif xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  SUBMIT=$(xcrun notarytool submit "$OUT" --keychain-profile "$PROFILE" --wait 2>&1) || true
  echo "$SUBMIT"
  if ! echo "$SUBMIT" | grep -q "status: Accepted"; then
    echo "Notarization did not succeed for $OUT. Not copying to Dropbox."
    exit 1
  fi
  xcrun stapler staple "$OUT"
  echo "Notarized: $OUT"
else
  echo "Built signed $OUT but did not notarize (no notary profile '$PROFILE'). Not copying to Dropbox."
  exit 1
fi

# Also copy the finished package into the shared Dropbox folder, replacing any older Pacer-*.pkg there
# (the copy in Pacer/Builds/<version>/ stays). Override the folder with PACER_SHARE_DIR, or set it to "" to skip.
# Only reached for a signed and notarized package.
SHARE_DIR=${PACER_SHARE_DIR-/Users/josh/Library/CloudStorage/Dropbox/Pacer_App-BETA}
if [ -n "$SHARE_DIR" ]; then
  if [ -d "$SHARE_DIR" ]; then
    rm -f -- "$SHARE_DIR"/Pacer-*.pkg(N)
    cp "$OUT" "$SHARE_DIR/" && echo "Copied to $SHARE_DIR (older packages there removed)"
  else
    echo "Share folder '$SHARE_DIR' not found; skipped copying the package."
  fi
fi
