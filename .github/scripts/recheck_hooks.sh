#!/usr/bin/env bash
# Makes the build hooks look again at what they made in an earlier run or on
# another machine, before a build that uses it. Nothing is built here, and what is
# still right is not built again.
#
# - The hook runner does not read a file of which the size and the time are as it
#   noted them (hooks_runner, dependencies_hash_file.dart). A copy or a restored
#   cache can have both the same and other content, such as another shader. Without
#   the time in its notes it compares the content.
# - It does not know which files a hook generates for the 3D engine, so it does
#   not miss them. When one is gone, or all of them, the notes of that hook go too,
#   and it runs again.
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

# The folder of each package that the runner with the notes <folder> knows, by what
# pub wrote next to them: "<name> <folder>".
packages() {
  local field value name='' tool
  tool=$(dirname "$1")
  [[ -f $tool/package_config.json ]] || return 0
  while read -r field value; do
    if [[ $field == name ]]; then name=$value; continue; fi
    value=$(printf '%b' "${value//%/\\x}")
    case $value in
      file:///[A-Za-z]:/*) value=${value#file:///} ;;
      file://*) value=${value#file://} ;;
      *) value=$tool/$value ;;
    esac
    echo "$name ${value%/}"
  done < <(grep -oE '"(name|rootUri)": *"[^"]*"' "$tool/package_config.json" | sed -E 's/^"([^"]*)": *"(.*)"$/\1 \2/')
}

# Whether every file is there that a hook noted it made in the folder <made>.
is_whole() {
  local made=$1 file
  [[ -f $made/manifest.json ]] || return 1
  while read -r file; do
    [[ -f $made/$file ]] || return 1
  done < <(sed -nE 's/^ *"file": "([^"]+)".*/\1/p' "$made/manifest.json")
}

for folder in "${notes[@]}"; do
  while read -r package root; do
    [[ -d $folder/$package ]] || continue
    grep -qE 'package:(flutter_scene|scene3d)/' "$root/hook/build.dart" 2>/dev/null || continue
    is_whole "$root/flutter_scene_generated" && continue
    echo "A file $package generates is gone, so its hook runs again"
    find "$folder/$package" -delete
  done < <(packages "$folder")
done
