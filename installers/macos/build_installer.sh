#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MACOS_DIR="$ROOT/installers/macos"
DIST="$MACOS_DIR/dist"
APP="$DIST/LocAlignR Installer.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/payload"

# Info.plist
APP_VERSION="$(awk '/^Version:/ {print $2; exit}' "$ROOT/DESCRIPTION")"
[[ "$APP_VERSION" == "$(sed -n 's/^APP_VERSION="\([^"]*\)"$/\1/p' "$MACOS_DIR/payload/install.sh")" ]] || { echo "Installer and DESCRIPTION versions differ" >&2; exit 1; }
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
  <dict>
    <key>CFBundleName</key>
    <string>LocAlignR Installer</string>
    <key>CFBundleDisplayName</key>
    <string>LocAlignR Installer</string>
    <key>CFBundleIdentifier</key>
    <string>org.localignr.installer</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>LocAlignRInstaller</string>
    <key>LSMinimumSystemVersion</key>
    <string>10.15</string>
  </dict>
</plist>
PLIST

# Launcher
cat > "$APP/Contents/MacOS/LocAlignRInstaller" <<'SH'
#!/bin/zsh
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PAYLOAD_DIR="$(cd "$APP_DIR/Resources/payload" && pwd)"
SCRIPT="$PAYLOAD_DIR/install.sh"

if [[ ! -f "$SCRIPT" ]]; then
  osascript -e 'display dialog "Missing installer script (install.sh)." buttons {"OK"} default button 1 with icon stop'
  exit 1
fi

chmod +x "$SCRIPT" 2>/dev/null || true
open -a Terminal "$SCRIPT"
exit 0
SH
chmod +x "$APP/Contents/MacOS/LocAlignRInstaller"

# Payload
cp "$MACOS_DIR/payload/install.sh" "$APP/Contents/Resources/payload/install.sh"
chmod +x "$APP/Contents/Resources/payload/install.sh"

# Zip
# Zip
mkdir -p "$DIST"
cd "$DIST"

for ZIP_NAME in \
  "LocAlignR-${APP_VERSION}-macOS-arm64.zip" \
  "LocAlignR-${APP_VERSION}-macOS-x86_64.zip"
do
  rm -f "$ZIP_NAME"
  ditto -c -k --sequesterRsrc --keepParent "LocAlignR Installer.app" "$ZIP_NAME"
done

cd "$ROOT"

echo "Built:"
echo "  $APP"
echo "  $DIST/LocAlignR-Installer-${APP_VERSION}-macOS-arm64.zip"
echo "  $DIST/LocAlignR-Installer-${APP_VERSION}-macOS-x86_64.zip"
