#!/bin/bash
# Launch each app in build/ for a few seconds, and fail if it exits (e.g. it can't find its resources).
# Usage: scripts/check-launch.sh [ClaudeMelt|CodexMelt|CopilotMelt ...] (checks all by default)
# The build directory is moved aside meanwhile, so the app can't fall back to the resources there.
set -euo pipefail

cd "$(dirname "$0")/.."

APPS=("$@")
if [ ${#APPS[@]} -eq 0 ]; then
  APPS=(ClaudeMelt CodexMelt CopilotMelt)
fi

if [ -e .build.hidden ]; then
  echo ".build.hidden exists, probably left by an interrupted run. Move it back to .build first." >&2
  exit 1
fi

pid=""
cleanup() {
  if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null || true
  fi
  if [ -e .build.hidden ] && [ ! -e .build ]; then
    mv .build.hidden .build
  fi
}
# Set the traps before moving .build, so a signal at any point restores it.
trap cleanup EXIT
# Bash skips the EXIT trap when a signal kills it, so turn signals into an exit.
trap 'exit 1' INT TERM HUP
mv .build .build.hidden

for NAME in "${APPS[@]}"; do
  "build/${NAME}.app/Contents/MacOS/${NAME}" &
  pid=$!
  sleep 5
  if ! kill -0 "$pid" 2>/dev/null; then
    status=0
    wait "$pid" || status=$?
    pid=""
    echo "$NAME exited at launch with status $status" >&2
    exit 1
  fi
  kill "$pid"
  { wait "$pid"; } 2>/dev/null || true
  pid=""
  echo "$NAME launched"
done
