#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="Mesa de Agentes.app"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
bundle="$scratch/$app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources/Web" "$scratch/Mesa.iconset" "$scratch/cache"
cp Web/index.html Web/style.css Web/app.js "$bundle/Resources/Web/"
bash ./compile-mac.sh App.swift "$bundle/MacOS/Mesa" "$scratch/cache"
swiftc -module-cache-path "$scratch/cache" Icon.swift -o "$scratch/icon"
"$scratch/icon" "$scratch/icon.png"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$scratch/icon.png" --out "$scratch/Mesa.iconset/icon_${size}x${size}.png" >/dev/null
done
sips -z 1024 1024 "$scratch/icon.png" --out "$scratch/Mesa.iconset/icon_512x512@2x.png" >/dev/null
/usr/bin/python3 - "$scratch/Mesa.iconset" "$bundle/Resources/Mesa.icns" <<'PYTHON'
import struct
import sys
from pathlib import Path

icons = {
    b"icp4": "icon_16x16.png",
    b"icp5": "icon_32x32.png",
    b"ic07": "icon_128x128.png",
    b"ic08": "icon_256x256.png",
    b"ic09": "icon_512x512.png",
    b"ic10": "icon_512x512@2x.png",
}
source = Path(sys.argv[1])
chunks = []
for kind, file in icons.items():
    png = (source / file).read_bytes()
    chunks.append(kind + struct.pack(">I", len(png) + 8) + png)
payload = b"".join(chunks)
Path(sys.argv[2]).write_bytes(b"icns" + struct.pack(">I", len(payload) + 8) + payload)
PYTHON
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDisplayName</key><string>Mesa de Agentes</string>
<key>CFBundleName</key><string>Mesa de Agentes</string>
<key>CFBundleIdentifier</key><string>br.local.mesa-agentes</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>Mesa</string>
<key>CFBundleIconFile</key><string>Mesa</string>
<key>CFBundleShortVersionString</key><string>1.0.3</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>13.3</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$bundle/Info.plist"
codesign --force --sign - "$scratch/$app"
ditto "$scratch/$app" "$app"
codesign --verify "$app"
