#!/usr/bin/env bash
# Decides which CI jobs a change needs, from the files it touches, and writes
# them to $GITHUB_OUTPUT:
#
#   core      true when the tests of the framework itself run
#   packages  a JSON list of the jobs that test the other packages, each the
#             packages it takes
#   install   true when what a person installs can have changed
#   devenv    true when the development shell can have changed
#   guard     true when the tests that play every example run
#   talks     a JSON list of {name, dirs, shard, shards, flags} for the examples
#             to test. Those that take seconds share one job
#   goldens   true when the pictures of the talks without 3D can have changed
#   space_jobs  a JSON list of the jobs the tests of what draws 3D run in
#             (space_tests.sh)
#   space_example  true when the example of presentor_3d runs
#   scenes    true when the pictures of the talks with 3D can have changed
#   scene_jobs  a JSON list of {tag, shard, shards} for the tests of those talks:
#             a job for each of their pictures, and one for each slide to play
#   web       true when the web build can have changed
#   desktop   true when the app or the command line can have changed on one of
#             the desktops
#
# Every job with a test the change can affect runs (affected_tests.sh). For a draft,
# which cannot be merged, those are all. A pull request that is ready also runs
# everything for a change to the framework, its packages, the lockfile or CI.
#
# Usage: ci_plan.sh <base ref or sha> [draft], or ci_plan.sh all for everything
# (pushes to the main branch, the nightly run and manual runs).
set -euo pipefail

base=${1:?base ref, or all}
stage=${2:-}
out=${GITHUB_OUTPUT:-/dev/stdout}

mapfile -t talks < <(
  .github/scripts/workspace.sh | grep '^examples/'
)
with_3d=$(.github/scripts/space_packages.sh)
draws_3d() { grep -qxF "$1" <<<"$with_3d"; }

# Examples whose tests take long enough to split over several machines.
shards_of() {
  case $1 in
    examples/starlink) echo 2 ;;
    *) echo 1 ;;
  esac
}

if [[ $base == all ]]; then
  changed=$'pubspec.yaml'
else
  changed=$(git diff --name-only "$base"...HEAD)
fi

matches() { grep -qE "$1" <<<"$changed"; }

everything='^(pubspec\.(yaml|lock)$|\.flutter-version$|analysis_options\.yaml$|\.github/|devenv\.)'
draft=false
if [[ $stage == draft && $base != all ]] && ! matches "$everything"; then draft=true; fi

core=false
if [[ $base == all ]] || matches "$everything|^(lib|test|packages|assets)/"; then core=true; fi
launcher=$core
matches '^apps/launcher/' && launcher=true
space=$core
matches '^third_party/' && space=true

# A job for each package with many tests and one for all others, so a new package
# is in there by itself. Those of presentor_3d have jobs of their own.
every_package=$(
  quick=()
  while read -r name; do
    [[ -d packages/presentor_$name/test ]] || continue
    case $name in
      3d) ;;
      cli | launcher) echo "$name" ;;
      *) quick+=("$name") ;;
    esac
  done < <(.github/scripts/workspace.sh | sed -nE 's|^packages/presentor_([a-z0-9_]+)$|\1|p')
  echo "${quick[*]}"
)
every_package=$(jq -cRn '[inputs | select(. != "")]' <<<"$every_package")
every_space_job=$(.github/scripts/space_tests.sh)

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
goldens=false
if [[ $launcher == true || ${#selected[@]} -gt 0 ]]; then goldens=true; fi
guard=$launcher
packages='[]'
[[ $core == true ]] && packages=$every_package
space_jobs='[]'
[[ $space == true ]] && space_jobs=$every_space_job
space_example=$space
install=$core
devenv=$core
web=$launcher
[[ $space == true ]] && web=true
matches '^(examples/|tool/web_check/)' && web=true

if [[ $draft == true ]]; then
  selected=() packages='[]' space_jobs='[]'
  core=false goldens=false scenes=false guard=false space_example=false devenv=false
  install=false web=false
  matches '^packages/presentor_(cli|studio|timing)/|^\.claude/' && install=true
  matches '^(lib|assets|apps/launcher|third_party|examples|tool/web_check|packages/presentor_(3d|cli|launcher|video))/' &&
    web=true
fi

if [[ $base != all ]]; then
  files=$(mktemp)
  echo "$changed" >"$files"
  affected=$(.github/scripts/affected_tests.sh "$files")
  tests_in() { grep -qE "^$1" <<<"$affected"; }
  in_launcher=$(grep '^apps/launcher/test/' <<<"$affected" || true)
  launcher_tests() { [[ -n $(.github/scripts/tagged_tests.sh "$@" <<<"$in_launcher") ]]; }
  tests_in 'test/' && core=true
  launcher_tests '' guard space && goldens=true
  launcher_tests space && scenes=true
  launcher_tests guard space && guard=true
  tests_in 'packages/presentor_3d/example/test/' && space_example=true
  for dir in "${talks[@]}"; do
    if tests_in "$dir/test/" && [[ " ${selected[*]} " != *" $dir "* ]]; then selected+=("$dir"); fi
  done
  if [[ $packages == '[]' ]]; then
    packages=$(
      jq -r '.[]' <<<"$every_package" | while read -r names; do
        kept=()
        for name in $names; do
          if tests_in "packages/presentor_$name/test/"; then kept+=("$name"); fi
        done
        echo "${kept[*]}"
      done | jq -cRn '[inputs | select(. != "")]'
    )
  fi
  if [[ $space_jobs == '[]' ]]; then
    space_jobs=$(
      jq -r '.[]' <<<"$every_space_job" | while read -r job; do
        while read -r file; do
          if [[ $file == test/* ]] && tests_in "packages/presentor_3d/$file"; then
            echo "$job"
            break
          fi
        done < <(cd packages/presentor_3d && ../../.github/scripts/space_tests.sh "$job")
      done | jq -cRn '[inputs]'
    )
  fi
fi

job_of() {
  local name=$1 flags=$2 shard=$3 shards=$4
  shift 4
  jq -cn --arg name "$name" --arg flags "$flags" --argjson shard "$shard" --argjson shards "$shards" \
    '{name: $name, dirs: ($ARGS.positional | join(" ")), shard: $shard, shards: $shards, flags: $flags}' --args "$@"
}

matrix=$(
  quick=()
  for dir in "${selected[@]}"; do
    [[ -d $dir/test ]] || continue
    name=${dir#examples/}
    shards=$(shards_of "$dir")
    if draws_3d "$dir"; then
      job_of "$name" "--enable-impeller --enable-flutter-gpu" 0 1 "$dir"
    elif ((shards > 1)); then
      for ((shard = 0; shard < shards; shard++)); do
        job_of "$name $((shard + 1))/$shards" "" "$shard" "$shards" "$dir"
      done
    else
      quick+=("$dir")
    fi
  done
  if ((${#quick[@]} == 1)); then job_of "${quick[0]#examples/}" "" 0 1 "${quick[0]}"; fi
  if ((${#quick[@]} > 1)); then job_of talks "" 0 1 "${quick[@]}"; fi
)
matrix=$(jq -cs . <<<"$matrix")

shopt -s nullglob
pictures=()
dark=()
for dir in "${talks[@]}"; do
  draws_3d "$dir" || continue
  pictures+=("apps/launcher/test/goldens/${dir##*/}"/*.png)
  dark+=("apps/launcher/test/goldens/${dir##*/}"/*_dark.png)
done
shopt -u nullglob
# Each slide has one dark picture. Without any picture yet, one job runs them all.
scene_jobs=$(
  jq -cn --argjson pictures "${#pictures[@]}" --argjson slides "${#dark[@]}" '
    def jobs($tag; $count): [$count, 1] | max as $shards
      | range($shards) | {tag: $tag, shard: ., shards: $shards};
    [jobs("golden"; $pictures), jobs("guard"; $slides)]
  '
)

desktop=false
if [[ $base == all ]] || matches '^(packages/presentor_(cli|launcher|studio|test|timing|video)/|apps/launcher/(lib|linux|macos|windows)/|lib/src/(platform|presentation)/|pubspec\.lock$|\.flutter-version$|\.github/|tool/start_app\.dart$)'; then
  desktop=true
fi

{
  echo "core=$core"
  echo "packages=$packages"
  echo "install=$install"
  echo "devenv=$devenv"
  echo "guard=$guard"
  echo "goldens=$goldens"
  echo "space_jobs=$space_jobs"
  echo "space_example=$space_example"
  echo "scenes=$scenes"
  echo "scene_jobs=$scene_jobs"
  echo "web=$web"
  echo "desktop=$desktop"
  echo "talks=$matrix"
} >>"$out"
