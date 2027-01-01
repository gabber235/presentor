#!/usr/bin/env bash
# Runs the tests of each folder in $DIRS with Flutter or, for a package without
# it, with Dart. It goes on after one that fails and names those at the end.
# It also runs on the old bash of a Mac.
#
# Usage: DIRS="<folder> <folder>" test_each.sh [argument of the tests]...
set -euo pipefail

failed=()
for dir in ${DIRS:?the folders to test}; do
  tool=dart
  if grep -q "sdk: flutter" "$dir/pubspec.yaml"; then tool=flutter; fi
  echo "::group::$dir"
  (cd "$dir" && "$tool" test "$@") || failed+=("$dir")
  echo "::endgroup::"
done
((${#failed[@]})) || exit 0
echo "::error::Tests failed in: ${failed[*]}"
exit 1
