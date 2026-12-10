#!/bin/bash
# Compile SwiftColor et l'installe dans ~/Applications/SwiftColor.app (usage local, signature ad-hoc).
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP="$HOME/Applications/SwiftColor.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/SwiftColor "$APP/Contents/MacOS/SwiftColor"
# Icône : pour la modifier, éditer Icon/make-icon.swift puis lancer Icon/make-icns.sh.
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Liste de noms de couleurs (meodai/color-names, licence MIT) avec sa licence et sa source.
cp Resources/colornames.csv Resources/colornames-LICENSE.txt Resources/colornames-SOURCE.txt "$APP/Contents/Resources/"
# Dossier de langue : macOS affiche alors ses menus standard (Édition, Fenêtre…) en français.
mkdir -p "$APP/Contents/Resources/fr.lproj"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>fr</string>
  <key>CFBundleLocalizations</key><array><string>fr</string></array>
  <key>CFBundleName</key><string>SwiftColor</string>
  <key>CFBundleDisplayName</key><string>SwiftColor</string>
  <key>CFBundleExecutable</key><string>SwiftColor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>io.github.carls-xyz.SwiftColor</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "Installé : $APP"
