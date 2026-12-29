#!/bin/bash
# Build release, assemble build/<App>.app, and sign it (ad hoc by default).
# Usage: scripts/build-app.sh [ClaudeMelt|CodexMelt|CopilotMelt ...] (builds all by default)
# Set CODESIGN_IDENTITY to sign with a Developer ID (Hardened Runtime) instead of ad hoc.
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
APPS=("$@")
if [ ${#APPS[@]} -eq 0 ]; then
  APPS=(ClaudeMelt CodexMelt CopilotMelt)
fi

BIN_DIR="$(swift build -c release --show-bin-path)"
# SwiftPM doesn't remove files that were moved out of a target, so start the resource bundles fresh.
rm -rf "$BIN_DIR"/AgentMelts_*.bundle

for NAME in "${APPS[@]}"; do
  case "$NAME" in
    ClaudeMelt) PROVIDER=ClaudeUsage ;;
    CodexMelt) PROVIDER=CodexUsage ;;
    CopilotMelt) PROVIDER=CopilotUsage ;;
    *) echo "unknown app: $NAME" >&2; exit 1 ;;
  esac

  BUNDLE_ID="im.p-chan.${NAME}"
  APP="build/${NAME}.app"

  swift build -c release --product "$NAME"

  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp "$BIN_DIR/$NAME" "$APP/Contents/MacOS/$NAME"
  # Resources such as translations (SwiftPM resource bundles)
  for TARGET in MeltCore MeltApp "$PROVIDER" "$NAME"; do
    cp -R "$BIN_DIR/AgentMelts_${TARGET}.bundle" "$APP/Contents/Resources/"
  done

  # App icon: compile the Icon Composer file into Assets.car (Liquid Glass) and an .icns fallback.
  # actool resolves relative paths from somewhere else, so pass absolute ones.
  xcrun actool "$PWD/Icons/${NAME}.icon" --compile "$PWD/$APP/Contents/Resources" \
    --platform macosx --minimum-deployment-target 26.0 --app-icon "$NAME" \
    --output-partial-info-plist "$PWD/$APP/actool.plist" >/dev/null
  rm "$APP/actool.plist"

  cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleName</key><string>${NAME}</string>
  <key>CFBundleDisplayName</key><string>${NAME}</string>
  <key>CFBundleExecutable</key><string>${NAME}</string>
  <key>CFBundleIconName</key><string>${NAME}</string>
  <key>CFBundleIconFile</key><string>${NAME}</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ja</string></array>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

  # SwiftPM records the deployment target as the SDK version in the binary.
  # macOS uses it to decide whether to apply the new design (Liquid Glass), so set the real SDK version.
  MIN_OS="26.0"
  SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
  vtool -set-build-version macos "$MIN_OS" "$SDK_VERSION" -replace \
    -output "$APP/Contents/MacOS/$NAME.tmp" "$APP/Contents/MacOS/$NAME"
  mv "$APP/Contents/MacOS/$NAME.tmp" "$APP/Contents/MacOS/$NAME"

  if [ "$CODESIGN_IDENTITY" = "-" ]; then
    codesign --force --sign - --timestamp=none "$APP"
  else
    # Notarization requires the Hardened Runtime and a secure timestamp.
    codesign --force --sign "$CODESIGN_IDENTITY" --options runtime --timestamp "$APP"
  fi
  codesign --verify --verbose=1 "$APP"
  echo "Built $APP"
done
