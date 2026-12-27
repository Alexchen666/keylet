#!/bin/bash
# Builds Keylet.app into ~/Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")"
command -v swiftc >/dev/null || { echo "Run this first: xcode-select --install"; exit 1; }
APP="$HOME/Applications/Keylet.app"
BIN="$(mktemp -d)/Keylet"
swiftc -O -swift-version 5 Convert.swift Currency.swift RateStore.swift Search.swift History.swift Layout.swift AppIndex.swift Clipboard.swift Hotkeys.swift Actions.swift Icons.swift Panel.swift App.swift main.swift -o "$BIN"
mkdir -p "$APP/Contents/MacOS" "$HOME/.config/keylet"
pkill -x Keylet || true
cp "$BIN" "$APP/Contents/MacOS/Keylet"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.keylet</string>
<key>CFBundleName</key><string>Keylet</string>
<key>CFBundleExecutable</key><string>Keylet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
# With a certificate of this name in your keychain, permissions survive rebuilds. Otherwise sign ad hoc.
IDENTITY="Keylet Signing"
security find-identity -p codesigning | grep "\"$IDENTITY\"" >/dev/null || { IDENTITY="-"; echo "No Keylet Signing certificate: permissions may reset."; }
codesign --force --sign "$IDENTITY" "$APP"
[ -f "$HOME/.config/keylet/config" ] || cp config.example "$HOME/.config/keylet/config"
open "$APP"
echo "Keylet is running (press cmd+space, or the palette hotkey in your config)."
