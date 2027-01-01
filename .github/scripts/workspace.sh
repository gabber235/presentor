#!/usr/bin/env bash
# Prints the folder of every package of the workspace, one on a line, in the
# order of pubspec.yaml. Every script that goes through the packages asks this.
# It also runs on the old bash of a Mac.
set -euo pipefail

sed -n '/^workspace:/,/^[^ ]/p' pubspec.yaml | sed -nE 's/^  - ([^ ]+)$/\1/p'
