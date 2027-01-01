#!/usr/bin/env bash
# Usage: tool/check.sh [all | changed [base]] [--list]
#
# Checks this repository and prints one line for each part and one for the
# result. What a part printed is in build/check/<part>.log, and a part that fails
# shows what failed.
#
#   all      locked dependencies, formatting, analysis and every test. The default
#   changed  formatting of what changed since <base>, analysis, and the tests the
#            change can affect (.github/scripts/affected_tests.sh). <base> is where
#            this branch left origin/main, unless given. Work that is not committed
#            counts
#   --list   only tell what would run
#
# The parts run side by side, the longest first. Together they start no more
# workers than there are cores, as a busy machine makes tests run into their time
# limit; CHECK_CORES sets another number of cores.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
mode=all base='' list=false
for argument in "$@"; do
  case $argument in
    --list) list=true ;;
    all | changed) mode=$argument ;;
    -*) sed -n '2,/^set /s/^# \{0,1\}//p' "$0"; exit 2 ;;
    *) base=$argument ;;
  esac
done

logs=build/check
mkdir -p "$logs"
find "$logs" -mindepth 1 -delete
all_tests=$logs/all_tests
tests=$logs/tests
git ls-files --cached --others --exclude-standard -- '*_test.dart' ':!third_party' |
  while read -r file; do if [[ -f $file ]]; then echo "$file"; fi; done | sort >"$all_tests"
if [[ $mode == all ]]; then
  cp "$all_tests" "$tests"
  git ls-files --cached --others --exclude-standard -- '*.dart' >"$logs/changed"
else
  base=$(git merge-base "${base:-origin/main}" HEAD)
  {
    git diff --name-only --no-renames "$base"
    git ls-files --others --exclude-standard
  } | sort -u >"$logs/changed"
  .github/scripts/affected_tests.sh "$logs/changed" >"$tests"
fi

# The cores this may use: a container can have fewer than the machine.
cores=${CHECK_CORES:-$(getconf _NPROCESSORS_ONLN)}
if [[ -z ${CHECK_CORES:-} && -r /sys/fs/cgroup/cpu.max ]]; then
  read -r quota period </sys/fs/cgroup/cpu.max
  if [[ $quota != max ]] && ((quota / period < cores)); then cores=$((quota / period)); fi
fi
if ((cores < 2)); then cores=2; fi

space_flags=(--enable-impeller --enable-flutter-gpu)

# A part, by about how long it takes, how many cores it takes, its name, the
# folder it runs in and its command.
parts=() commands=() lengths=() widths=()
part() {
  lengths+=("$1")
  widths+=("$(($2 < cores ? $2 : cores))")
  parts+=("$3")
  shift 3
  commands+=("$(printf '%q ' "$@")")
}

# The tests of one package with the tags <wanted> and without <unwanted>, by name
# when only some of them are affected.
package_part() {
  local dir=$1 name=$2 wanted_tag=$3 unwanted_tag=$4 tool=flutter flags=(--no-pub) length width=2 workers
  shift 4
  local wanted=() count
  tagged() { tests_of "$dir" "$1" | .github/scripts/tagged_tests.sh "$wanted_tag" "$unwanted_tag"; }
  while read -r file; do wanted+=("${file#"$dir"/}"); done < <(tagged "$tests")
  ((${#wanted[@]})) || return 0
  count=$(tagged "$all_tests" | wc -l)
  grep -q "sdk: flutter" "$dir/pubspec.yaml" || { tool=dart flags=(); }
  length=${#wanted[@]}
  if ((length > 30)); then width=3; fi
  workers=$width
  # Without a graphics card, drawing 3D takes about two cores for each worker.
  if [[ "$*" == *--enable-flutter-gpu* ]]; then
    length=$((length * 20))
    width=$((cores / 2 > 2 ? cores / 2 : 2))
    workers=$((width / 2))
  fi
  if [[ -n $wanted_tag ]]; then flags+=(--tags "$wanted_tag"); fi
  if [[ -n $unwanted_tag ]]; then flags+=(--exclude-tags "$unwanted_tag"); fi
  if ((${#wanted[@]} == count)); then wanted=(); fi
  part "$length" "$width" "$name" "$dir" "$tool" test "${flags[@]}" --concurrency "$workers" \
    --reporter failures-only "$@" "${wanted[@]}"
}

packages=$(echo .; sed -n '/^workspace:/,/^[^ ]/p' pubspec.yaml | sed -nE 's/^  - ([^ ]+)$/\1/p')

# The test files of a package, without those of the packages inside it.
tests_of() {
  if [[ $1 == . ]]; then grep '^test/' "$2" || true; return; fi
  grep "^$1/test/" "$2" || true
}

mapfile -t dart_files < <(while read -r file; do
  if [[ $file == *.dart && -f $file ]]; then echo "$file"; fi
done <"$logs/changed")
if ((${#dart_files[@]})); then
  part 20 1 format . dart format --output=none --set-exit-if-changed "${dart_files[@]}"
fi
if [[ -s $logs/changed ]]; then part 30 2 analyze . flutter analyze --no-pub; fi
with_3d=$(.github/scripts/space_packages.sh)
for dir in $packages; do
  name=${dir//\//_}
  [[ $dir == . ]] && name=presentor
  if grep -qs "^  space:" "$dir/dart_test.yaml"; then
    package_part "$dir" "$name" '' space
    package_part "$dir" "$name-3d" space '' "${space_flags[@]}"
  elif grep -qxF "$dir" <<<"$with_3d"; then
    package_part "$dir" "$name" '' '' "${space_flags[@]}"
  else
    package_part "$dir" "$name" '' ''
  fi
done

mapfile -t order < <(
  for at in "${!parts[@]}"; do echo "${lengths[at]} $at"; done | sort -rn | cut -d' ' -f2
)

echo "$(wc -l <"$tests" | tr -d ' ') of $(wc -l <"$all_tests" | tr -d ' ') test files, ${#parts[@]} parts"
if $list; then
  for at in "${order[@]}"; do echo "  ${parts[at]}: ${commands[at]}"; done
  exit
fi

started=$SECONDS
flutter pub get --enforce-lockfile >"$logs/packages.log" 2>&1 || {
  cat "$logs/packages.log"
  exit 1
}
.github/scripts/recheck_hooks.sh

run_part() {
  local name=$1 folder busy=''
  eval "set -- $2"
  folder=$1
  shift
  # Two test runs of one package write the same build folder.
  if [[ $2 == test ]]; then
    busy=$logs/busy-${folder//\//_}
    until mkdir "$busy" 2>/dev/null; do sleep 0.5; done
  fi
  run_command "$name" "$folder" "$@"
  if [[ -n $busy ]]; then rmdir "$busy"; fi
}

run_command() {
  local name=$1 folder=$2 began=$SECONDS
  shift 2
  if (cd "$folder" && "$@") >"$logs/$name.log" 2>&1; then
    printf 'ok      %-28s %4ds\n' "$name" $((SECONDS - began))
    return
  fi
  touch "$logs/$name.failed"
  printf 'FAILED  %-28s %4ds  %s\n%s\n' "$name" $((SECONDS - began)) "$logs/$name.log" \
    "$(tail -n 15 "$logs/$name.log" | sed 's/^/        /')"
}

# One line in the pipe is one free core.
mkfifo "$logs/free"
exec 8<>"$logs/free"
give_back() { for ((i = 0; i < $1; i++)); do echo >&8; done; }
give_back "$cores"
for at in "${order[@]}"; do
  for ((i = 0; i < widths[at]; i++)); do read -r -u 8; done
  {
    run_part "${parts[at]}" "${commands[at]}"
    give_back "${widths[at]}"
  } &
done
wait

failed=$(find "$logs" -name '*.failed' | wc -l | tr -d ' ')
if ((failed)); then
  echo "$failed of ${#parts[@]} parts failed, $((SECONDS - started))s"
  exit 1
fi
echo "All ${#parts[@]} parts passed, $((SECONDS - started))s"
