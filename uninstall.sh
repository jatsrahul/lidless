#!/bin/bash
# Removes Lidless completely and puts normal sleep back.

set -uo pipefail

APP_NAME="Lidless"
BUNDLE_ID="com.lidless.app"

echo "==> Stopping Lidless"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" >/dev/null 2>&1 || true
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
sleep 1

echo "==> Restoring normal sleep (your Mac password may be asked)"
sudo /usr/bin/pmset -a disablesleep 0
sudo rm -f /etc/sudoers.d/lidless

echo "==> Removing files"
rm -f "$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
rm -rf "$HOME/Applications/$APP_NAME.app"
defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true

echo
echo "Lidless is removed. This Mac sleeps normally again."
