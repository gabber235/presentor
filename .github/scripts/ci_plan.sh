#!/usr/bin/env bash
# Decides which CI jobs a change needs, from the files it touches, and writes
# them to $GITHUB_OUTPUT:
#
#   core      true when the framework, its packages, the lockfile or CI changed:
#             then every job runs, the guard tests included
#   launcher  true when the launcher app changed (or core)
#   talks     a JSON list of {dir, shard, shards, flags} for each example to
#             test
#   goldens   true when any example, the launcher or core changed
#   space     true when what draws 3D changed: core or our copy of the engine
#   space_jobs  a JSON list of the jobs its tests run in (space_tests.sh); its
#             example runs with them
#   scenes    true when the pictures of the talks with 3D can have changed
#   web       true when the web build can have changed
#   desktop   true when the app or the command line can have changed on one of
#             the desktops
#
# A draft cannot be merged, so there a change to presentor_3d itself counts as
# one to what draws 3D and not as one to the framework. Once the pull request is
# ready for review everything runs.
#
# Usage: ci_plan.sh <base ref or sha> [draft], or ci_plan.sh all for everything
# (pushes to the main branch, the nightly run and manual runs).
set -euo pipefail

base=${1:?base ref, or all}
stage=${2:-}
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

own_3d='^packages/presentor_3d/(lib|shaders|hook|test|example)/'
space=false
if matches "^third_party/|$own_3d"; then space=true; fi
if [[ $stage == draft ]]; then changed=$(grep -vE "$own_3d" <<<"$changed" || true); fi

core=false
if [[ $base == all ]] || matches '^(lib/|test/|packages/|assets/|pubspec\.(yaml|lock)$|\.flutter-version$|analysis_options\.yaml$|\.github/|devenv\.)'; then
  core=true
fi
launcher=$core
matches '^apps/launcher/' && launcher=true
[[ $core == true ]] && space=true

draws_3d() { grep -qE '^  presentor_3d:' "$1/pubspec.yaml"; }

selected=()
scenes=$space
[[ $launcher == true ]] && scenes=true
for dir in "${talks[@]}"; do
  if [[ $core == true ]] || matches "^$dir/"; then
    selected+=("$dir")
    if draws_3d "$dir"; then scenes=true; fi
  elif [[ $space == true ]] && draws_3d "$dir"; then
    selected+=("$dir")
  fi
done

matrix=$(
  for dir in "${selected[@]}"; do
    shards=$(shards_of "$dir")
    flags=
    if draws_3d "$dir"; then flags="--enable-impeller --enable-flutter-gpu"; fi
    for ((shard = 0; shard < shards; shard++)); do
      jq -cn --arg dir "$dir" --argjson shard "$shard" --argjson shards "$shards" --arg flags "$flags" \
        '{dir: $dir, shard: $shard, shards: $shards, flags: $flags, name: ($dir | sub("^examples/"; "")) + (if $shards > 1 then " \($shard + 1)/\($shards)" else "" end)}'
    done
  done | jq -cs .
)

goldens=false
if [[ $launcher == true || ${#selected[@]} -gt 0 ]]; then goldens=true; fi

web=$launcher
[[ $space == true ]] && web=true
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
  echo "space=$space"
  echo "space_jobs=$(.github/scripts/space_tests.sh)"
  echo "scenes=$scenes"
  echo "web=$web"
  echo "desktop=$desktop"
} >>"$out"
