#!/bin/bash
# Launch each app in build/ for a few seconds, and fail if it exits (e.g. it can't find its resources).
# Usage: scripts/check-launch.sh [ClaudeMelt|CodexMelt ...] (checks both by default)
# The build directory is moved aside meanwhile, so the app can't fall back to the resources there.
set -euo pipefail

cd "$(dirname "$0")/.."

APPS=("$@")
if [ ${#APPS[@]} -eq 0 ]; then
  APPS=(ClaudeMelt CodexMelt)
fi

mv .build .build.hidden
trap 'mv .build.hidden .build' EXIT

for NAME in "${APPS[@]}"; do
  "build/${NAME}.app/Contents/MacOS/${NAME}" &
  pid=$!
  sleep 5
  if ! kill -0 "$pid" 2>/dev/null; then
    status=0
    wait "$pid" || status=$?
    echo "$NAME exited at launch with status $status" >&2
    exit 1
  fi
  kill "$pid"
  { wait "$pid"; } 2>/dev/null || true
  echo "$NAME launched"
done
