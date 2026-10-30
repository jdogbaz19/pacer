#!/bin/zsh
# Rebuilds the docs for the current version: renders Pacer's own views with sample data into docs/images, then
# makes docs/Pacer-<version>-Feature-Guide.pdf from docs/FEATURES-<version>.md and docs/Pacer-<version>-README.pdf
# from README.md. Update the Markdown first; this only redraws the pictures and PDFs.
# Needs Python 3 (a venv with the "markdown" package is set up in build/docs on first run).
set -e
cd "$(dirname "$0")/.."
VERSION=$(grep -o 'MARKETING_VERSION = [^;]*' Pacer.xcodeproj/project.pbxproj | head -1 | sed 's/.* = //')
BUILD=$(grep -o 'CURRENT_PROJECT_VERSION = [^;]*' Pacer.xcodeproj/project.pbxproj | head -1 | sed 's/.* = //')
GUIDE=docs/FEATURES-$VERSION.md
[ -f "$GUIDE" ] || { echo "No $GUIDE. Write the guide for $VERSION first (start from the previous version's)."; exit 1; }
WORK=build/docs
APP=$WORK/Shots.app/Contents

# 1. Compile the renderer with copies of the app's sources.
rm -rf "$WORK/src" "$WORK/Shots.app"
mkdir -p "$WORK/src" "$APP/MacOS" "$APP/Resources" docs/images
cp Pacer/*.swift Shared/*.swift PacerWidget/PacerWidget.swift "$WORK/src/"
rm "$WORK/src/App.swift"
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
"$WORK/venv/bin/python" scripts/docs/build_pdf.py "$GUIDE" "$WORK/guide.html"
"$WORK/html2pdf" "$PWD/$WORK/guide.html" "$PWD/docs/Pacer-$VERSION-Feature-Guide.pdf"
"$WORK/venv/bin/python" scripts/docs/build_pdf.py README.md "$WORK/readme.html"
"$WORK/html2pdf" "$PWD/$WORK/readme.html" "$PWD/docs/Pacer-$VERSION-README.pdf"
echo "Made docs/Pacer-$VERSION-Feature-Guide.pdf and docs/Pacer-$VERSION-README.pdf ($VERSION, build $BUILD)"
