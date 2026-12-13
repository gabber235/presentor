#!/usr/bin/env bash
# Usage: tool/app_icons.sh <app folder>...
#
# Writes Presentor's icon, assets/brand/icon-1024.png, over the icons that
# `flutter create` made in each app folder, for every platform the app has:
# macOS gets the rounded square on Apple's grid, Windows and the web
# favicon and Android a rounded square without margin, iOS and the web
# icons the full square (iOS rounds it itself), and the maskable web icons
# the art shrunk into the safe circle. Needs ImageMagick 7.
#
# After running it on apps/launcher, run dart run tool/bundle.dart in
# packages/presentor_cli so presentor create and upgrade carry the icons.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
master="$root/assets/brand/icon-1024.png"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# rounded <size of the square> <out>: the master scaled into a rounded
# square of that size, centred on a clear canvas of 1024 pixels.
rounded() {
  local inner=$1 out=$2
  local radius=$((inner * 225 / 1000))
  magick -size "${inner}x${inner}" xc:black -fill white \
    -draw "roundrectangle 0,0,$((inner - 1)),$((inner - 1)),$radius,$radius" \
    "$work/mask.png"
  magick "$master" -resize "${inner}x${inner}" -alpha set \
    \( "$work/mask.png" -alpha off \) \
    -compose CopyAlpha -composite -compose Over \
    -background none -gravity center -extent 1024x1024 \
    "$out"
}

rounded 824 "$work/macos.png"
rounded 1024 "$work/square.png"
magick "$master" \( "$master" -resize 80% \) -gravity center -composite \
  "$work/maskable.png"

write() {
  local source=$1 size=$2 out=$3
  magick "$source" -resize "${size}x${size}" -strip \
    -define png:exclude-chunks=date,time,tIME "PNG32:$out"
}

for app in "$@"; do
  macos="$app/macos/Runner/Assets.xcassets/AppIcon.appiconset"
  if [ -d "$macos" ]; then
    for size in 16 32 64 128 256 512 1024; do
      write "$work/macos.png" "$size" "$macos/app_icon_$size.png"
    done
  fi

  ios="$app/ios/Runner/Assets.xcassets/AppIcon.appiconset"
  if [ -d "$ios" ]; then
    for file in "$ios"/Icon-App-*.png; do
      name=$(basename "$file" .png)
      points=${name#Icon-App-}
      points=${points%%x*}
      scale=${name##*@}
      scale=${scale%x}
      size=$(awk "BEGIN { printf \"%d\", $points * $scale }")
      magick "$master" -resize "${size}x${size}" -background white \
        -alpha remove -alpha off -strip \
        -define png:exclude-chunks=date,time,tIME "PNG24:$file"
    done
  fi

  web="$app/web"
  if [ -d "$web" ]; then
    write "$work/square.png" 16 "$web/favicon.png"
    for size in 192 512; do
      write "$master" "$size" "$web/icons/Icon-$size.png"
      write "$work/maskable.png" "$size" "$web/icons/Icon-maskable-$size.png"
    done
  fi

  android="$app/android/app/src/main/res"
  if [ -d "$android" ]; then
    for density in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
      write "$work/square.png" "${density#*:}" \
        "$android/mipmap-${density%%:*}/ic_launcher.png"
    done
  fi

  windows="$app/windows/runner/resources/app_icon.ico"
  if [ -f "$windows" ]; then
    magick "$work/square.png" -strip \
      -define icon:auto-resize=256,64,48,32,24,16 "$windows"
  fi
done
