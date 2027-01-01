#!/usr/bin/env bash
# Makes the build hooks look again at what they made in an earlier run or on
# another machine, before a build that uses it. Nothing is built here, and what is
# still right is not built again.
#
# - The hook runner does not read a file of which the size and the time are as it
#   noted them (hooks_runner, dependencies_hash_file.dart). A copy or a restored
#   cache can have both the same and other content, such as another shader. Without
#   the time in its notes it compares the content.
# - It does not know which files the 3D hook generates, so it does not miss them.
#   When one is gone, the notes of that hook go too, and it runs again.
#
# Usage, in the root of the repository: recheck_hooks.sh
set -euo pipefail
shopt -s nullglob

notes=()
for folder in .dart_tool/hooks_runner build/standalone/*/.dart_tool/hooks_runner; do
  if [[ -d $folder ]]; then notes+=("$folder"); fi
done
((${#notes[@]})) || exit 0

find "${notes[@]}" -name '*dependencies_hash_file.json' | while read -r file; do
  sed -E 's/,"last_modified":[0-9]+//g' "$file" >"$file.new"
  mv "$file.new" "$file"
done

# Whether every file is there that the 3D hook noted it made in the folder <made>.
is_whole() {
  local made=$1 file
  [[ -f $made/manifest.json ]] || return 1
  while read -r file; do
    [[ -f $made/$file ]] || return 1
  done < <(sed -nE 's/^ *"file": "([^"]+)".*/\1/p' "$made/manifest.json")
}

for made in packages/*/flutter_scene_generated; do
  is_whole "$made" && continue
  package=$(basename "$(dirname "$made")")
  for folder in "${notes[@]}"; do
    [[ -d $folder/$package ]] || continue
    echo "A file $package generates is gone, so its hook runs again"
    find "$folder/$package" -delete
  done
done
