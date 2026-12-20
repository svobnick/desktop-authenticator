#!/bin/bash
# Builds the release binary and wraps it into build/Desktop Authenticator.app.
# It is signed with an Apple Development certificate when this Mac has one (SIGN_IDENTITY picks
# which), so every build keeps the same signature and the Keychain's "Always Allow" lasts; with
# no certificate it falls back to an ad hoc signature, which the Keychain asks about after every build.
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
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning | grep -o '"Apple Development: Your Name ([A-Z0-9]*)"' | head -1 | tr -d '"' || true)"
fi
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Signed with ${IDENTITY:-an ad hoc signature}"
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
