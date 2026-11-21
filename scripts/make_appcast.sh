#!/bin/zsh
# Run after scripts/release.sh. Zips the notarized app, signs it with the Sparkle key in your Keychain
# and rebuilds ../../Builds/updates/appcast.xml. Every entry points at its own release (tag v<version>-<build>),
# so older zips stay in that folder. No deltas are made: their files are never uploaded.
# With PUBLISH=yes it first checks the app is notarized and stapled, then creates the GitHub release
# jdogbaz19/pacer-releases tag v<version>-<build> and uploads the new zip and appcast.xml.
# One-time setup: Sparkle's generate_keys already stored the private key in your Keychain (back it up with
#   generate_keys -x pacer-sparkle-key.pem   and keep that file somewhere private).
set -e
cd "$(dirname "$0")/.."
APP=build/export/Pacer.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")
OUT=../../Builds/updates
REPO=jdogbaz19/pacer-releases
TAG="v$VERSION-$BUILD"
ZIP="Pacer-$VERSION-$BUILD.zip"
DOWNLOAD_PREFIX="https://github.com/$REPO/releases/download/$TAG/"
if [ "${PUBLISH:-no}" = yes ]; then
  xcrun stapler validate "$APP" >/dev/null 2>&1 && spctl -a -vv "$APP" 2>&1 | grep -q "source=Notarized Developer ID" \
    || { echo "Not publishing: $APP is not notarized and stapled. Run scripts/release.sh with notarization set up first."; exit 1; }
fi
mkdir -p "$OUT"
# Deltas from earlier runs are not on GitHub, so move them out of the feed folder.
mkdir -p "$OUT/archive"
for d in "$OUT"/*.delta(N); do mv "$d" "$OUT/archive/"; done
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/$ZIP"
BIN=$(find ~/Library/Developer/Xcode/DerivedData/Pacer-*/SourcePackages -name generate_appcast -type f | head -1)
"$BIN" --download-url-prefix "$DOWNLOAD_PREFIX" --maximum-deltas 0 "$OUT"
# generate_appcast gives every entry this release's prefix. Point each entry at the release its own zip belongs to
# (Pacer-<version>-<build>.zip is uploaded to v<version>-<build>).
FEED="$OUT/appcast.xml"
# generate_appcast keeps entries from the existing feed, including old delta items whose files were never uploaded.
perl -0pi -e 's#\s*<sparkle:deltas>.*?</sparkle:deltas>##gs' "$FEED"
sed -E 's#releases/download/v[^/"]+/(Pacer-([^"/]+)\.zip)#releases/download/v\2/\1#g' "$FEED" > "$FEED.tmp"
mv "$FEED.tmp" "$FEED"
# Check the feed before anything is uploaded.
grep -q "releases/download/$TAG/$ZIP\"" "$FEED" || { echo "appcast.xml does not point $ZIP at $TAG. Not publishing."; exit 1; }
for z in "$OUT"/Pacer-*.zip(N); do
  name=${z:t}
  ver=${name#Pacer-}; ver=${ver%.zip}
  grep -q "releases/download/v$ver/$name\"" "$FEED" || { echo "appcast.xml does not point $name at v$ver. Not publishing."; exit 1; }
done
if grep -q '\.delta' "$FEED"; then echo "appcast.xml lists a delta, which is not uploaded. Not publishing."; exit 1; fi
# The feed URL points at releases/latest/download/appcast.xml, so each release carries the full appcast.
if [ "${PUBLISH:-no}" = yes ]; then
  gh release create "$TAG" "$OUT/$ZIP" "$FEED" --repo "$REPO" --title "Pacer $VERSION ($BUILD)" --notes "${NOTES:-Pacer $VERSION (build $BUILD)}"
else
  echo "Made $FEED. To publish: PUBLISH=yes scripts/make_appcast.sh (creates release $TAG on $REPO)."
fi
