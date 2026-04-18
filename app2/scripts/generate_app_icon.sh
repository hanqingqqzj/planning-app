#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <source-image-path>"
  exit 1
fi

SOURCE="$1"
DEST="/Users/zhaohanqing/Desktop/app/PlannerApp/Assets.xcassets/AppIcon.appiconset"

if [[ ! -f "$SOURCE" ]]; then
  echo "Source image not found: $SOURCE"
  exit 1
fi

mkdir -p "$DEST"

make_icon() {
  local size="$1"
  local name="$2"
  sips -s format png -z "$size" "$size" "$SOURCE" --out "$DEST/$name" >/dev/null
}

make_icon 1024 "Icon-1024.png"
make_icon 40 "Icon-20@2x.png"
make_icon 60 "Icon-20@3x.png"
make_icon 58 "Icon-29@2x.png"
make_icon 87 "Icon-29@3x.png"
make_icon 80 "Icon-40@2x.png"
make_icon 120 "Icon-40@3x.png"
make_icon 120 "Icon-60@2x.png"
make_icon 180 "Icon-60@3x.png"
make_icon 20 "Icon-20@1x.png"
make_icon 40 "Icon-20@2x-ipad.png"
make_icon 29 "Icon-29@1x.png"
make_icon 58 "Icon-29@2x-ipad.png"
make_icon 40 "Icon-40@1x.png"
make_icon 80 "Icon-40@2x-ipad.png"
make_icon 76 "Icon-76@1x.png"
make_icon 152 "Icon-76@2x.png"
make_icon 167 "Icon-83.5@2x.png"

echo "App icons generated in: $DEST"
