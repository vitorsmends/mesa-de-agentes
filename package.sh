#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
test -x "Mesa de Agentes.app/Contents/MacOS/Mesa"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
installer="$work/Instalar Mesa de Agentes.app"
mkdir -p "$installer/Contents/MacOS" "$installer/Contents/Resources"
cp Installer.sh "$installer/Contents/Resources/"
bash ./compile-mac.sh InstallerMain.swift "$installer/Contents/MacOS/Instalar" "$work/cache"
cp "Mesa de Agentes.app/Contents/Resources/Mesa.icns" "$installer/Contents/Resources/"
ditto "Mesa de Agentes.app" "$installer/Contents/Resources/Mesa de Agentes.app"
cat > "$installer/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>br.local.mesa-agentes.instalador</string>
<key>CFBundleName</key><string>Instalar Mesa de Agentes</string>
<key>CFBundleExecutable</key><string>Instalar</string>
<key>CFBundleIconFile</key><string>Mesa</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>4</string>
<key>CFBundleShortVersionString</key><string>1.0.3</string>
<key>LSMinimumSystemVersion</key><string>13.3</string>
</dict></plist>
PLIST
plutil -lint "$installer/Contents/Info.plist"
codesign --force --sign - "$installer"
codesign --verify --deep --strict "$installer"
ditto -c -k --keepParent "$installer" "$work/Mesa-de-Agentes-macOS.zip"
mv "$work/Mesa-de-Agentes-macOS.zip" .
