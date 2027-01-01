#!/usr/bin/env bash
# Usage: tool/update_goldens.sh
#
# Redraws the golden images of the current branch on CI (Linux), waits for
# the run and pulls the commit it pushes. Push your branch first.
set -euo pipefail

branch=$(git rev-parse --abbrev-ref HEAD)
git fetch --quiet origin "$branch"
if [ "$(git rev-parse HEAD)" != "$(git rev-parse "origin/$branch")" ]; then
  echo "Push $branch first, so CI draws the goldens of your latest commit." >&2
  exit 1
fi

newest() {
  gh run list --workflow update-goldens.yml --branch "$branch" --limit 1 \
    --json databaseId --jq ".[0].databaseId // 0"
}

before=$(newest)
gh workflow run update-goldens.yml --ref "$branch"
run=$before
for _ in {1..30}; do
  sleep 2
  run=$(newest)
  [ "$run" = "$before" ] || break
done
if [ "$run" = "$before" ]; then
  echo "GitHub did not list the new run within a minute. Look at the Actions tab." >&2
  exit 1
fi
gh run watch "$run" --exit-status
git pull --ff-only origin "$branch"
