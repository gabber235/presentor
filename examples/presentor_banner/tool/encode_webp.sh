#!/usr/bin/env bash
# Encodes a lossless 30 fps film into a looping animated webp whose last
# frame is exactly its first, so the loop wraps without a seam.
#
#   encode_webp.sh <film.mkv> <out.webp> <exact from second> [from-to ...]
#
# A lossy animated webp only repaints what changes, so still parts carry
# their encoding error along and no longer match the clean first frame by
# the end. The film is therefore lossy up to the given second, then one
# full lossless frame and lossless to the end: from there every frame
# equals the film, the last one included. That one frame settles the
# error, so pick a second where nearly everything moves anyway.
#
# Each from-to span, in seconds, is lossless too. Lossy webp halves the
# colour resolution, which leaves dark smudges around small saturated
# shapes on a dark page; a span keeps such a moment clean. QUALITY sets the
# lossy quality (82 by default). Needs ffmpeg and libwebp.
set -euo pipefail

film="$1"
webp="$2"
exact_second="$3"
shift 3
spans=("$@")
quality="${QUALITY:-82}"

tmp="$(mktemp -d)"
trap 'rm -r "$tmp"' EXIT

ffmpeg -loglevel error -i "$film" -pix_fmt rgb24 "$tmp/%04d.png"
frames=("$tmp"/*.png)
count=${#frames[@]}
frame_at() { awk -v s="$1" 'BEGIN { print int(s * 30 + 0.5) }'; }
exact_from=$(frame_at "$exact_second")

# Whether frame $1 lies in one of the lossless spans.
in_span() {
  local span
  for span in "${spans[@]}"; do
    (($1 >= $(frame_at "${span%-*}") && $1 < $(frame_at "${span#*-}"))) && return 0
  done
  return 1
}

# Frame i runs from round(i * 1000 / 30) ms, so the loop keeps its length.
start_ms() { echo $(((($1) * 1000 + 15) / 30)); }
args=(-loop 0 -m 6)
for ((i = 0; i < count; i++)); do
  duration=$(($(start_ms $((i + 1))) - $(start_ms "$i")))
  if ((i == 0 || i >= exact_from)) || in_span "$i"; then
    mode=(-lossless)
  else
    mode=(-lossy -q "$quality")
  fi
  args+=(-d "$duration" "${mode[@]}" "${frames[$i]}")
done
img2webp "${args[@]}" -o "$tmp/draft.webp" >/dev/null

# The encoder merges frames that repeat, so find the first frame that
# starts at or after exact_from and swap it for the whole film frame.
rebuild=()
key_done=0
elapsed=0
while read -r number x y duration dispose blend; do
  start=$(((elapsed * 30 + 500) / 1000))
  file="$tmp/frame-$number.webp"
  if ((!key_done && start >= exact_from)); then
    cwebp -quiet -lossless -z 9 "${frames[$start]}" -o "$file"
    x=0 y=0 blend=no
    key_done=1
  else
    webpmux -get frame "$number" "$tmp/draft.webp" -o "$file" 2>/dev/null
  fi
  rebuild+=(-frame "$file" "+$duration+$x+$y+$([[ $dispose == background ]] && echo 1 || echo 0)$([[ $blend == yes ]] && echo +b || echo -b)")
  elapsed=$((elapsed + duration))
done < <(webpmux -info "$tmp/draft.webp" |
  awk '/^ *[0-9]+:/ { sub(":", "", $1); print $1, $5, $6, $7, $8, $9 }')
webpmux "${rebuild[@]}" -loop 0 -bgcolor 255,255,255,255 -o "$webp" 2>/dev/null
