#!/bin/bash
# Builds the release binary and wraps it into build/Desktop Authenticator.app, signed ad hoc.
# With --install, also copies the app to ~/Applications (replacing an older copy) and starts it.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Desktop Authenticator"
APP="build/$NAME.app"

swift build -c release --product DesktopAuthenticator
BIN="$(swift build -c release --show-bin-path)/DesktopAuthenticator"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DesktopAuthenticator"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/" && \
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    TARGET="$HOME/Applications/$NAME.app"
    mkdir -p "$HOME/Applications"
    pkill -x DesktopAuthenticator || true
    rm -rf "$TARGET"
    ditto "$APP" "$TARGET"
    open "$TARGET"
    echo "Installed $TARGET"
fi
