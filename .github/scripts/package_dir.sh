#!/usr/bin/env bash
# Prints the folder of a published package of this repository, or fails when
# release-please-config.json releases no package of that name.
#
# Usage: package_dir.sh <package name>
set -euo pipefail

name=${1:?package name}
config=$(dirname "$0")/../../release-please-config.json
jq -er --arg name "$name" \
  '.packages | to_entries[] | select(.value.component == $name) | .key' "$config"
