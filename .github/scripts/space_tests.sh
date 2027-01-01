#!/usr/bin/env bash
# Lists what one CI job gives flutter test in packages/presentor_3d, one
# argument on a line, or the names of all jobs as JSON without an argument.
# Software draws the 3D there, so the files that take minutes each have a job of
# their own, split over more than one where that is still long, and "other" is
# every file no job names, so a new one is never left out. The example of the
# package has a job of its own in ci.yml.
#
# Usage, in packages/presentor_3d: space_tests.sh [job]
set -euo pipefail

slow=(film life light model opening ready room_lamp room_mirror room_shade room_sky space)

# Files whose tests take long enough to split over several machines.
shards_of() {
  case $1 in
    light | room_mirror) echo 2 ;;
    *) echo 1 ;;
  esac
}

jobs=()
for file in "${slow[@]}"; do
  shards=$(shards_of "$file")
  if ((shards == 1)); then
    jobs+=("$file")
    continue
  fi
  for ((shard = 1; shard <= shards; shard++)); do
    jobs+=("$file $shard/$shards")
  done
done
jobs+=(other)

if (($# == 0)); then
  jq -cn '$ARGS.positional' --args "${jobs[@]}"
  exit
fi

[[ " ${jobs[*]} " == *" $1 "* ]] || { echo "No job $1" >&2; exit 1; }

if [[ $1 != other ]]; then
  read -r file part <<<"$1"
  [[ -f test/${file}_test.dart ]] || { echo "No test/${file}_test.dart" >&2; exit 1; }
  if [[ -n $part ]]; then
    echo "--total-shards=${part#*/}"
    echo "--shard-index=$((${part%/*} - 1))"
  fi
  echo "test/${file}_test.dart"
  exit
fi

while read -r file; do
  name=${file#test/}
  [[ " ${slow[*]} " == *" ${name%_test.dart} "* ]] || echo "$file"
done < <(find test -name '*_test.dart' | sort)
