#!/usr/bin/env bash
# Usage: tool/presentor.sh <talks folder> [presentor arguments]
#
# Runs the presentor command line of this checkout on a talks folder, whose
# packages it resolves with. `dart run` compiles the whole command line on
# every start, which takes longer than most commands, so this keeps a compiled
# copy in the folder's .dart_tool, named by the contents of its sources, its
# packages and the Dart SDK, so a copy of anything else never runs.
set -euo pipefail

export PRESENTOR_FOLDER=$1
shift
packages=$(cd "$(dirname "${BASH_SOURCE[0]}")/../packages" && pwd)
script=$packages/presentor_cli/bin/presentor.dart
config=$PRESENTOR_FOLDER/.dart_tool/package_config.json

# Without packages, dart fetches them first.
[[ -f $config ]] || exec dart run "$script" "$@"

fingerprint=$(
  {
    command -v dart
    dart --version 2>&1
    printf "%s\n" "$script" "$config"
    find "$packages"/presentor_{cli/bin,cli/lib,studio/lib,timing/lib} \
      -name '*.dart' -print0 | sort -z | xargs -0 cat "$config"
  } | cksum | tr ' ' '-'
)
compiled=$PRESENTOR_FOLDER/.dart_tool/presentor_cli-$fingerprint.dill

# Compiled beside its place and moved there, so commands side by side never
# run half a copy. A command line that does not compile runs from source,
# which says why.
if [[ ! -f $compiled ]]; then
  making=$compiled.$$
  if dart compile kernel --packages="$config" --verbosity=error \
    -o "$making" "$script" >/dev/null 2>&1; then
    mv "$making" "$compiled"
    find "$PRESENTOR_FOLDER/.dart_tool" -maxdepth 1 -name 'presentor_cli-*.dill' \
      ! -path "$compiled" -exec rm -f {} +
  fi
  rm -f "$making"
fi

[[ -f $compiled ]] && script=$compiled
exec dart run --packages="$config" "$script" "$@"
