#!/bin/bash
# Print the release notes for one app: GitHub's generated notes, keeping only the pull requests
# that changed what goes into that app, so one app's notes don't list the other apps' changes.
# Usage: scripts/release-notes.sh <ClaudeMelt|CodexMelt|CopilotMelt> <tag> [previous-tag]
# Needs gh with access to the repository (set GH_TOKEN in CI) and the tags fetched locally.
set -euo pipefail

cd "$(dirname "$0")/.."

APP="$1"
TAG="$2"
PREVIOUS="${3:-}"

case "$APP" in
  ClaudeMelt) PROVIDER=ClaudeUsage ;;
  CodexMelt) PROVIDER=CodexUsage ;;
  CopilotMelt) PROVIDER=CopilotUsage ;;
  *) echo "unknown app: $APP" >&2; exit 1 ;;
esac

# What scripts/build-app.sh puts into the app.
PATHS=(
  Package.swift
  Package.resolved
  "Sources/$APP"
  "Sources/$PROVIDER"
  Sources/MeltApp
  Sources/MeltCore
  "Icons/$APP.icon"
  scripts/build-app.sh
)

# Squash merges end the subject with the pull request number, such as "fix: … (#8)".
RANGE="${PREVIOUS:+$PREVIOUS..}$TAG"
PRS="$(git log --format=%s "$RANGE" -- "${PATHS[@]}" | sed -nE 's/.*\(#([0-9]+)\)$/\1/p')"

REPO="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
NOTES="$(gh api -X POST "repos/$REPO/releases/generate-notes" \
  -f tag_name="$TAG" ${PREVIOUS:+-f previous_tag_name="$PREVIOUS"} --jq .body)"

# Drop the list items that link to other pull requests, and keep everything else.
FILTERED="$(printf '%s\n' "$NOTES" | PRS="$PRS" awk '
  BEGIN { n = split(ENVIRON["PRS"], prs, "\n"); for (i = 1; i <= n; i++) keep[prs[i]] = 1 }
  /^\* .* in https:\/\/github\.com\/[^ ]+\/pull\/[0-9]+$/ {
    pr = $0; sub(/.*\/pull\//, "", pr)
    if (!(pr in keep)) next
  }
  { print }
')"

# Without any pull request left, drop the empty heading and keep the changelog link.
# A here-string, not a pipe: grep -q exits early, and pipefail would turn printf's SIGPIPE into a miss.
if ! grep -q '^\* ' <<< "$FILTERED"; then
  FILTERED="$(printf '%s\n' "$FILTERED" | grep -v "^## What's Changed$" | sed '/./,$!d')"
fi
printf '%s\n' "$FILTERED"
