#!/usr/bin/env bash
# Lists the test files of packages/presentor_3d that one CI job runs, or the
# names of all jobs as JSON without an argument. Software draws the 3D there,
# so the files that take minutes each have a job of their own, and "other" is
# every file no job names, so a new one is never left out.
#
# Usage, in packages/presentor_3d: space_tests.sh [job]
set -euo pipefail

slow=(film light room_lamp room_mirror room_shade room_sky)

if (($# == 0)); then
  jq -cn '$ARGS.positional' --args "${slow[@]}" other
  exit
fi

if [[ $1 != other ]]; then
  [[ -f test/$1_test.dart ]] || { echo "No test/$1_test.dart" >&2; exit 1; }
  echo "test/$1_test.dart"
  exit
fi

for file in test/*_test.dart; do
  name=$(basename "$file" _test.dart)
  [[ " ${slow[*]} " == *" $name "* ]] || echo "$file"
done
