#!/usr/bin/env bash
# Films the banner in both themes and encodes the README's looping webp
# files. Run it from the repository's devenv shell; it needs ffmpeg and
# libwebp (the shell has libwebp).
#
#   examples/presentor_banner/tool/render.sh [output folder]
#
# Each theme is filmed lossless (.mkv), so the webp starts from the exact
# frames and the first and last frame meet without a seam. The films and an
# mp4 preview stay in the output folder (build/banner by default); the webp
# files go to assets/readme/.
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
out="${1:-$root/build/banner}"
mkdir -p "$out"
cd "$root"

for theme in light dark; do
  presentor deck film presentor_banner --theme "$theme" --fps 30 \
    --output "$out/banner-$theme.mkv"
  # Lossless from the middle of the deal, where the dealer and every
  # letter move and hide the one frame that settles the lossy error, and
  # while the ball hops over the name, where lossy blocks smudge the page
  # around it.
  "$root/examples/presentor_banner/tool/encode_webp.sh" "$out/banner-$theme.mkv" \
    "$root/assets/readme/banner-$theme.webp" 17.73 0.6-4.85
  ffmpeg -y -loglevel error -i "$out/banner-$theme.mkv" \
    -c:v libx264 -crf 18 -pix_fmt yuv420p -an "$out/banner-$theme.mp4"
done
ls -l "$root"/assets/readme/banner-*.webp
