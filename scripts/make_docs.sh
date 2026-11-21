#!/bin/zsh
# Rebuilds the two documents for the current version and build: renders Pacer's own views with sample data into
# docs/images, then makes
#   <PDF folder>/Pacer-Update-<version>-build-<build>.pdf  from docs/UPDATE-<version>-build-<build>.md  (what changed since the last update guide)
#   <PDF folder>/Pacer-User-Manual-<version>.pdf           from docs/USER-MANUAL.md                    (what the app does and how to use it)
# The PDF folder is Pacer/Docmuments /Manuals and update guids (two levels up; the odd spelling and trailing
# spaces are the real folder names). Update the Markdown first; this only redraws the pictures and PDFs.
# Needs Python 3 (a venv with the "markdown" package is set up in build/docs on first run).
set -e
cd "$(dirname "$0")/.."
VERSION=$(grep -o 'MARKETING_VERSION = [^;]*' Pacer.xcodeproj/project.pbxproj | head -1 | sed 's/.* = //')
BUILD=$(grep -o 'CURRENT_PROJECT_VERSION = [^;]*' Pacer.xcodeproj/project.pbxproj | head -1 | sed 's/.* = //')
UPDATE=docs/UPDATE-$VERSION-build-$BUILD.md
MANUAL=docs/USER-MANUAL.md
[ -f "$UPDATE" ] || { echo "No $UPDATE. Write the update guide for $VERSION (build $BUILD) first."; exit 1; }
[ -f "$MANUAL" ] || { echo "No $MANUAL."; exit 1; }
WORK=build/docs
APP=$WORK/Shots.app/Contents

# 1. Compile the renderer with copies of the app's sources.
rm -rf "$WORK/src" "$WORK/Shots.app"
mkdir -p "$WORK/src" "$APP/MacOS" "$APP/Resources" docs/images
cp Pacer/*.swift Shared/*.swift PacerWidget/PacerWidget.swift "$WORK/src/"
rm "$WORK/src/App.swift"
# The renderer is built without Sparkle, so swap the real updater for a stub with the same shape.
cat > "$WORK/src/Updater.swift" <<'SWIFT'
import SwiftUI
final class Updater: ObservableObject {
    static let shared = Updater()
    @Published private(set) var canCheck = false
    func checkForUpdates() {}
    var automaticallyChecks: Bool { get { true } set {} }
}
SWIFT
cp scripts/docs/Shots.swift "$WORK/src/main.swift"
python3 scripts/docs/patch_sources.py "$WORK/src"
xcrun actool Pacer/Assets.xcassets --compile "$APP/Resources" --platform macosx --minimum-deployment-target 14.0 \
  --app-icon AppIcon --output-partial-info-plist /dev/null >/dev/null
cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>shots</string><key>CFBundleIdentifier</key><string>com.joshbrawley.pacer.docshots</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string><key>CFBundleVersion</key><string>$BUILD</string><key>LSUIElement</key><true/><key>CFBundlePackageType</key><string>APPL</string></dict></plist>
PLIST
xcrun swiftc -swift-version 5 -enable-bare-slash-regex -target arm64-apple-macos14.0 -O "$WORK"/src/*.swift -o "$APP/MacOS/shots"
codesign -s - --force "$WORK/Shots.app" 2>/dev/null

# 2. Render the pictures.
"$APP/MacOS/shots" "$PWD/docs/images"

# 3. Make the PDFs.
[ -x "$WORK/venv/bin/python" ] || { python3 -m venv "$WORK/venv" && "$WORK/venv/bin/pip" install -q markdown; }
xcrun swiftc -O scripts/docs/html2pdf.swift -o "$WORK/html2pdf"
PDF_DIR="../../Docmuments /Manuals and update guids "
mkdir -p "$PDF_DIR"
UPDATE_PDF="$PDF_DIR/Pacer-Update-$VERSION-build-$BUILD.pdf"
MANUAL_PDF="$PDF_DIR/Pacer-User-Manual-$VERSION.pdf"
"$WORK/venv/bin/python" scripts/docs/build_pdf.py "$UPDATE" "$WORK/update.html"
"$WORK/html2pdf" "$PWD/$WORK/update.html" "$(cd "$PDF_DIR" && pwd)/${UPDATE_PDF:t}"
"$WORK/venv/bin/python" scripts/docs/build_pdf.py "$MANUAL" "$WORK/manual.html"
"$WORK/html2pdf" "$PWD/$WORK/manual.html" "$(cd "$PDF_DIR" && pwd)/${MANUAL_PDF:t}"
echo "Made $UPDATE_PDF and $MANUAL_PDF ($VERSION, build $BUILD)"
