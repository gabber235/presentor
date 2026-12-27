#!/usr/bin/env bash
# Decides which CI jobs a change needs, from the files it touches, and writes
# them to $GITHUB_OUTPUT:
#
#   core      true when the framework, its packages, the lockfile or CI changed:
#             then every job runs, the guard tests included
#   launcher  true when the launcher app changed (or core)
#   talks     a JSON list of {dir, shard, shards} for each example to test
#   goldens   true when any example, the launcher or core changed
#   web       true when the web build can have changed
#   desktop   true when the app or the command line can have changed on one of
#             the desktops
#
# Usage: ci_plan.sh <base ref or sha>, or ci_plan.sh all for everything (pushes
# to the main branch, the nightly run and manual runs).
set -euo pipefail

base=${1:?base ref, or all}
out=${GITHUB_OUTPUT:-/dev/stdout}

# Every example package of the workspace with tests of its own, from the root
# pubspec.
talks=()
while read -r dir; do
  [[ -d $dir/test ]] && talks+=("$dir")
done < <(sed -nE 's/^  - (examples\/[^ ]+)$/\1/p' pubspec.yaml)

# Examples whose tests take long enough to split over several machines.
shards_of() {
  case $1 in
    examples/starlink) echo 4 ;;
    *) echo 1 ;;
  esac
}

if [[ $base == all ]]; then
  changed=$'pubspec.yaml'
else
  changed=$(git diff --name-only "$base"...HEAD)
fi

matches() { grep -qE "$1" <<<"$changed"; }

core=false
if [[ $base == all ]] || matches '^(lib/|test/|packages/|assets/|pubspec\.(yaml|lock)$|\.flutter-version$|analysis_options\.yaml$|\.github/|devenv\.)'; then
  core=true
fi
launcher=$core
matches '^apps/launcher/' && launcher=true

selected=()
for dir in "${talks[@]}"; do
  if [[ $core == true ]] || matches "^$dir/"; then
    selected+=("$dir")
  fi
done

matrix=$(
  for dir in "${selected[@]}"; do
    shards=$(shards_of "$dir")
    for ((shard = 0; shard < shards; shard++)); do
      jq -cn --arg dir "$dir" --argjson shard "$shard" --argjson shards "$shards" \
        '{dir: $dir, shard: $shard, shards: $shards, name: ($dir | sub("^examples/"; "")) + (if $shards > 1 then " \($shard + 1)/\($shards)" else "" end)}'
    done
  done | jq -cs .
)

goldens=false
if [[ $launcher == true || ${#selected[@]} -gt 0 ]]; then goldens=true; fi

web=$launcher
matches '^(examples/|tool/web_check/)' && web=true

desktop=false
if [[ $base == all ]] || matches '^(packages/presentor_(cli|launcher|studio|video)/|apps/launcher/(lib|linux|macos|windows)/|lib/src/(platform|presentation)/|pubspec\.lock$|\.flutter-version$|\.github/|tool/start_app\.dart$)'; then
  desktop=true
fi

{
  echo "core=$core"
  echo "launcher=$launcher"
  echo "talks=$matrix"
  echo "goldens=$goldens"
  echo "web=$web"
  echo "desktop=$desktop"
} >>"$out"
