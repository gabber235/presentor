#!/usr/bin/env bash
# Films the banner in both themes and encodes the README's looping webp
# files. Run it from the repository's devenv shell; it needs ffmpeg.
#
#   examples/presentor_banner/tool/render.sh [output folder]
#
# The mp4 films stay in the output folder (build/banner by default) for a
# look; the webp files go to assets/readme/.
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
out="${1:-$root/build/banner}"
mkdir -p "$out"
cd "$root"

for theme in light dark; do
  presentor deck film presentor_banner --theme "$theme" --fps 30 \
    --output "$out/banner-$theme.mp4"
  # Every frame, looping forever; lossy at a quality that keeps the text
  # sharp, with the encoder free to mix lossy and lossless blocks.
  ffmpeg -y -loglevel error -i "$out/banner-$theme.mp4" \
    -c:v libwebp_anim -lossless 0 -quality 82 -compression_level 6 \
    -loop 0 -an "$root/assets/readme/banner-$theme.webp"
done
ls -l "$root"/assets/readme/banner-*.webp
