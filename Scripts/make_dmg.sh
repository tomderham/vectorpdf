#!/bin/bash
# Packages an app into a DMG whose window shows it beside the Applications folder, with an arrow
# from one to the other. Scripts/build_dmg.sh signs and notarizes the result.
#
# Usage: Scripts/make_dmg.sh <app> <dmg> <volume name>
#
# Finder lays out the window, so this needs a logged-in session. The first time, macOS asks to let
# the terminal control Finder (System Settings > Privacy & Security > Automation).
# The window's picture comes from Resources/DMG/generate_background.swift.
set -euo pipefail

APP="${1:?app}"
DMG="${2:?dmg}"
VOLUME_NAME="${3:?volume name}"
BACKGROUND="$(cd "$(dirname "$0")/.." && pwd)/Resources/DMG/background.tiff"
APP_FILE="$(basename "$APP")"
WORK="$(mktemp -d)"
DEVICE=""
cleanup() {
    [ -z "$DEVICE" ] || hdiutil detach "$DEVICE" -force -quiet || true
    rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$WORK/staging/.background"
cp -R "$APP" "$WORK/staging/"
cp "$BACKGROUND" "$WORK/staging/.background/background.tiff"
ln -s /Applications "$WORK/staging/Applications"

hdiutil create -volname "$VOLUME_NAME" -srcfolder "$WORK/staging" -fs HFS+ -format UDRW -quiet "$WORK/layout.dmg"
ATTACHED="$(hdiutil attach "$WORK/layout.dmg" -readwrite -noverify -noautoopen)"
DEVICE="$(awk '/^\/dev\// { print $1; exit }' <<< "$ATTACHED")"
# Another volume may have the name already, and this one then gets a number after it.
MOUNT="$(sed -n 's|.*\(/Volumes/.*\)$|\1|p' <<< "$ATTACHED" | head -1)"

# The positions are the icons' centers, and match the arrow in the picture.
if ! osascript - "$(basename "$MOUNT")" "$APP_FILE" <<'APPLESCRIPT'
on run {volumeName, appFile}
    with timeout of 60 seconds
        tell application "Finder"
            tell disk volumeName
                open
                delay 1
                set current view of container window to icon view
                set toolbar visible of container window to false
                set statusbar visible of container window to false
                set pathbar visible of container window to false
                set bounds of container window to {200, 140, 860, 568}
                set viewOptions to the icon view options of container window
                set arrangement of viewOptions to not arranged
                set icon size of viewOptions to 128
                set text size of viewOptions to 14
                set background picture of viewOptions to file ".background:background.tiff"
                set position of item appFile of container window to {170, 195}
                set position of item "Applications" of container window to {490, 195}
                update without registering applications
                delay 2
                close
            end tell
        end tell
    end timeout
end run
APPLESCRIPT
then
    echo "error: Finder couldn't lay out the DMG's window. Allow your terminal to control Finder in System Settings > Privacy & Security > Automation, then try again." >&2
    exit 1
fi

# Finder writes the layout a moment after the window closes.
for _ in $(seq 20); do [ -s "$MOUNT/.DS_Store" ] && break; sleep 0.5; done
[ -s "$MOUNT/.DS_Store" ] || { echo "error: Finder didn't save the DMG window's layout" >&2; exit 1; }
# hdiutil leaves Finder information on some of the files it copies, which a strict check of the
# app's signature refuses.
xattr -rd com.apple.FinderInfo "$MOUNT/$APP_FILE"
codesign --verify --deep --strict "$MOUNT/$APP_FILE"
rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes"
sync
for _ in $(seq 10); do hdiutil detach "$DEVICE" -quiet && { DEVICE=""; break; }; sleep 1; done
[ -z "$DEVICE" ] || { echo "error: couldn't eject the DMG being made" >&2; exit 1; }

rm -f "$DMG"
hdiutil convert "$WORK/layout.dmg" -format UDZO -imagekey zlib-level=9 -quiet -o "$DMG"
