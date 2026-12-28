#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Makes the web icons, the app logo and every wallpaper size from the masters in design/. Needs only macOS (sips).
# App icon variants (dark, tinted, Mac) are masters of their own in App/Assets.xcassets/AppIcon.appiconset; only the Mac sizes are made here.
set -euo pipefail
cd "$(dirname "$0")/.."; A=App/Assets.xcassets; W=web/src/img; D=design; mkdir -p "$W"
png() { sips -s format png -z "$3" "$3" "$1" --out "$2" > /dev/null; }
jpg() { sips -s format jpeg -s formatOptions 72 -Z "$3" "$1" --out "$2" > /dev/null; }
for s in 512 256 128 64 32 16; do png $A/AppIcon.appiconset/mac-1024.png $A/AppIcon.appiconset/mac-$s.png $s; done
png $D/app-store/AppStoreIcon-1024.png $W/icon-512.png 512; png $D/app-store/AppStoreIcon-1024.png $W/icon-192.png 192; png $D/app-store/AppStoreIcon-1024.png $W/apple-touch-icon.png 180; png $D/app-store/AppStoreIcon-1024.png $W/favicon-32.png 32
for i in 1 2 3; do png $D/logo/heliosflow-logo-1024.png "$A/Logo.imageset/logo@${i}x.png" $((128 * i)); done; cp "$A/Logo.imageset/logo@2x.png" $W/logo.png
for w in aegean light dark; do
  N="$(tr '[:lower:]' '[:upper:]' <<< "${w:0:1}")${w:1}"; S=$A/Wallpaper$N.imageset
  jpg $D/wallpaper/heliosflow-$w-iphone-1320x2868.jpg $W/wall-$w-tall.jpg 1912 & jpg $D/wallpaper/heliosflow-$w-mac-5120x2880.jpg $W/wall-$w-wide.jpg 2560 &
  jpg $D/wallpaper/heliosflow-$w-iphone-1320x2868.jpg $S/iphone.jpg 2868 & jpg $D/wallpaper/heliosflow-$w-ipad-landscape-2752x2064.jpg $S/ipad.jpg 2752 & jpg $D/wallpaper/heliosflow-$w-mac-5120x2880.jpg $S/mac.jpg 3840 &
done; wait
echo "Assets written to $A and $W"
