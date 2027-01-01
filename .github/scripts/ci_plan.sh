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
#   web       true when the web build can have changed
#   desktop   true when the app or the command line can have changed on one of
#             the desktops
#
# A pull request that is ready runs everything for a change to the framework, its
# packages, the lockfile or CI. A draft cannot be merged, so it runs the jobs
# with a test the change can affect (affected_tests.sh), and the rest once it is
# ready for review.
#
# Usage: ci_plan.sh <base ref or sha> [draft], or ci_plan.sh all for everything
# (pushes to the main branch, the nightly run and manual runs).
set -euo pipefail

base=${1:?base ref, or all}
stage=${2:-}
out=${GITHUB_OUTPUT:-/dev/stdout}

# Every package of the workspace by its name, and every example among them, from
# the root pubspec.
declare -A folder_of=()
talks=()
while read -r dir; do
  folder_of[$(sed -nE 's/^name: *([a-z0-9_]+).*/\1/p' "$dir/pubspec.yaml")]=$dir
  if [[ $dir == examples/* ]]; then talks+=("$dir"); fi
done < <(sed -n '/^workspace:/,/^[^ ]/p' pubspec.yaml | sed -nE 's/^  - ([^ ]+)$/\1/p')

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

dependencies_of() {
  sed -n '/^dependencies:/,/^[^ #]/p' "$1/pubspec.yaml" | sed -nE 's/^  ([a-z0-9_]+):.*/\1/p'
}

# Whether an example draws 3D, itself or through packages of the workspace, as
# TalksFolder.hasSpace finds it.
draws_3d() {
  local open=("$1") seen=' ' dir name
  while ((${#open[@]})); do
    dir=${open[-1]}
    unset 'open[-1]'
    while read -r name; do
      [[ $name == presentor_3d ]] && return
      [[ $seen == *" $name "* ]] && continue
      seen+="$name "
      if [[ -n ${folder_of[$name]:-} ]]; then open+=("${folder_of[$name]}"); fi
    done < <(dependencies_of "$dir")
  done
  return 1
}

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
packages='["cli","launcher","test timing studio video"]'
[[ $core == true ]] || packages='[]'
space_jobs=$(.github/scripts/space_tests.sh)
[[ $space == true ]] || space_jobs='[]'
space_example=$space
install=$core
devenv=$core
web=$launcher
[[ $space == true ]] && web=true
matches '^(examples/|tool/web_check/)' && web=true

if [[ $draft == true ]]; then
  files=$(mktemp)
  echo "$changed" >"$files"
  affected=$(.github/scripts/affected_tests.sh "$files")
  tests_in() { grep -qE "^$1" <<<"$affected"; }
  yes_when() { if "$@"; then echo true; else echo false; fi; }
  core=$(yes_when tests_in 'test/')
  goldens=$(yes_when tests_in 'apps/launcher/test/goldens_test')
  scenes=$(yes_when tests_in 'apps/launcher/test/space_')
  guard=$(yes_when tests_in 'apps/launcher/test/[^gs]|apps/launcher/test/spinning')
  space_example=$(yes_when tests_in 'packages/presentor_3d/example/test/')
  packages=$(
    jq -r '.[]' <<<"$packages" | while read -r names; do
      kept=()
      for name in $names; do
        if tests_in "packages/presentor_$name/test/"; then kept+=("$name"); fi
      done
      echo "${kept[*]}"
    done | jq -cRn '[inputs | select(. != "")]'
  )
  space_jobs=$(
    jq -r '.[]' <<<"$space_jobs" | while read -r job; do
      while read -r file; do
        if [[ $file == test/* ]] && tests_in "packages/presentor_3d/$file"; then
          echo "$job"
          break
        fi
      done < <(cd packages/presentor_3d && ../../.github/scripts/space_tests.sh "$job")
    done | jq -cRn '[inputs]'
  )
  selected=()
  for dir in "${talks[@]}"; do
    if tests_in "$dir/test/"; then selected+=("$dir"); fi
  done
  install=$(yes_when matches '^packages/presentor_(cli|studio|timing)/|^\.claude/')
  devenv=false
  web=$(yes_when matches '^(lib|assets|apps/launcher|third_party|examples|tool/web_check|packages/presentor_(3d|cli|launcher|video))/')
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

desktop=false
if [[ $base == all ]] || matches '^(packages/presentor_(cli|launcher|studio|test|video)/|apps/launcher/(lib|linux|macos|windows)/|lib/src/(platform|presentation)/|pubspec\.lock$|\.flutter-version$|\.github/|tool/start_app\.dart$)'; then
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
  echo "web=$web"
  echo "desktop=$desktop"
  echo "talks=$matrix"
} >>"$out"
