#!/bin/bash
# Lidless installer. Builds the menu bar app on this Mac and starts it.
#
#   ./install.sh               build, install and start Lidless
#   ./install.sh --build-only  just compile into ./build (used by the build check)

set -euo pipefail

APP_NAME="Lidless"
BUNDLE_ID="com.lidless.app"
VERSION="1.0.0"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$ROOT/build"
APP_BUILD="$BUILD_DIR/$APP_NAME.app"
APP_DEST="$HOME/Applications/$APP_NAME.app"
AGENT_PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
SUDOERS_FILE="/etc/sudoers.d/lidless"

BUILD_ONLY=0
if [ "${1:-}" = "--build-only" ]; then
  BUILD_ONLY=1
fi

say() { printf '\n==> %s\n' "$1"; }
fail() { printf '\nLidless install stopped: %s\n' "$1" >&2; exit 1; }

# --- Checks -----------------------------------------------------------------

[ "$(uname -s)" = "Darwin" ] || fail "Lidless only runs on macOS."

MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MAJOR" -ge 11 ] || fail "macOS 11 (Big Sur) or later is needed."

if ! xcode-select -p >/dev/null 2>&1 || ! command -v swiftc >/dev/null 2>&1; then
  say "Apple's free Command Line Tools are needed to build Lidless."
  xcode-select --install >/dev/null 2>&1 || true
  fail "A macOS window has opened to install them. When it finishes, run ./install.sh again."
fi

# --- Build ------------------------------------------------------------------

say "Building $APP_NAME"
rm -rf "$BUILD_DIR"
mkdir -p "$APP_BUILD/Contents/MacOS"

swiftc -O -swift-version 5 \
  "$ROOT/Sources/Lidless/main.swift" \
  -o "$APP_BUILD/Contents/MacOS/$APP_NAME" \
  -framework AppKit -framework IOKit

cat > "$APP_BUILD/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$APP_NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP_BUILD" >/dev/null 2>&1 || true

if [ "$BUILD_ONLY" -eq 1 ]; then
  say "Build finished: $APP_BUILD"
  exit 0
fi

# --- Permission to switch sleep on and off without a password --------------

say "Allowing Lidless to switch sleep on and off (your Mac password is asked once)"
USER_NAME="$(id -un)"
RULE_TMP="$(mktemp)"
cat > "$RULE_TMP" <<RULE
# Added by Lidless. Lets $USER_NAME run only these two commands without a password.
$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
RULE
if ! /usr/sbin/visudo -cf "$RULE_TMP" >/dev/null; then
  rm -f "$RULE_TMP"
  fail "could not prepare the permission rule."
fi
sudo install -m 0440 -o root -g wheel "$RULE_TMP" "$SUDOERS_FILE"
rm -f "$RULE_TMP"

# --- Install and start ------------------------------------------------------

say "Installing to $APP_DEST"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" >/dev/null 2>&1 || true
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
sleep 1
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$APP_DEST"
cp -R "$APP_BUILD" "$APP_DEST"

cat > "$AGENT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$BUNDLE_ID</string>
  <key>ProgramArguments</key>
  <array>
    <string>$APP_DEST/Contents/MacOS/$APP_NAME</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key><false/>
  </dict>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

say "Starting $APP_NAME"
launchctl bootstrap "gui/$(id -u)" "$AGENT_PLIST"

cat <<DONE

Lidless is running. Look for the bolt icon in the menu bar.

  - Always On is ticked by default: this Mac stays awake, lid closed included.
  - Click the icon and untick Always On to let the Mac sleep normally.
  - It starts by itself every time you log in.
  - To remove it: ./uninstall.sh

DONE
