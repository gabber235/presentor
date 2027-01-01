#!/usr/bin/env bash
# Prints of the Dart test files on its input, one on a line, those that run with
# flutter test --tags <wanted> --exclude-tags <unwanted>, by the @Tags of each
# file. flutter test fails for files of which it has nothing to run. A file whose
# tags cannot be read always counts.
#
# Usage: tagged_tests.sh <wanted tag or ""> [unwanted tag]...
set -euo pipefail

wanted=${1?the tag they have, or an empty text}
shift
files=$(cat)
[[ -n $files ]] || exit 0
{
  while read -r file; do echo "file $file"; done <<<"$files"
  xargs awk -f "$(dirname "$0")/dart_heads.awk" <<<"$files"
} | awk -v wanted="$wanted" -v unwanted=" $* " '
  $1 == "file" { order[++count] = $2; fits[$2] = wanted == "" }
  $1 == "tag" && $3 == wanted { fits[$2] = 1 }
  $1 == "tag" && index(unwanted, " " $3 " ") { never[$2] = 1 }
  $1 == "unclear" { always[$2] = 1 }
  END {
    for (i = 1; i <= count; i++) {
      file = order[i]
      if (file in always || (fits[file] && !(file in never))) print file
    }
  }
'
