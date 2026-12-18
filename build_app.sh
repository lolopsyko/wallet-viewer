#!/bin/zsh
# Construit « Mon Wallet.app » (app macOS native) à partir de macos/main.swift et template.html.
set -euo pipefail
cd "$(dirname "$0")"

APP="Mon Wallet.app"
BUILD=".build-macos"
rm -rf "$APP" "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD"

echo "→ Compilation"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  -framework Cocoa -framework WebKit \
  macos/main.swift -o "$APP/Contents/MacOS/MonWallet"

echo "→ Ressources"
cp template.html "$APP/Contents/Resources/"
# Librairie QR embarquée pour fonctionner hors ligne (sinon repli sur le CDN).
QR="$BUILD/qrcode.min.js"
if [[ -f macos/qrcode.min.js ]] || curl -fsSL https://cdnjs.cloudflare.com/ajax/libs/qrcode-generator/1.4.4/qrcode.min.js -o macos/qrcode.min.js; then
  cp macos/qrcode.min.js "$APP/Contents/Resources/"
else
  echo "  (qrcode.min.js non téléchargé : l'app utilisera le CDN)"
fi

echo "→ Icône"
swiftc -swift-version 5 macos/make_icon.swift -o "$BUILD/make_icon"
"$BUILD/make_icon" "$BUILD/icon.png"
ICONSET="$BUILD/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$BUILD/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$BUILD/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Mon Wallet</string>
  <key>CFBundleDisplayName</key><string>Mon Wallet</string>
  <key>CFBundleIdentifier</key><string>local.applewallet.monwallet</string>
  <key>CFBundleExecutable</key><string>MonWallet</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>fr</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

echo "→ Signature ad hoc"
codesign --force --deep --sign - "$APP"
rm -rf "$BUILD"
echo "✓ $APP prêt — ouvrez-le avec : open \"$APP\""
