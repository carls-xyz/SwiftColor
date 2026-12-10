#!/bin/bash
# Régénère Icon/AppIcon.icns à partir du dessin de Icon/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")"
swift make-icon.swift icon-1024.png
rm -rf AppIcon.iconset && mkdir AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s icon-1024.png --out AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) icon-1024.png --out AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns AppIcon.iconset -o AppIcon.icns
rm -rf AppIcon.iconset
echo "Icône régénérée : Icon/AppIcon.icns"
