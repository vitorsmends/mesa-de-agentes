#!/bin/bash
set -euo pipefail

source="$1"
output="$2"
cache="$3"

if [[ "${MESA_UNIVERSAL:-}" == 1 ]]; then
    for arch in arm64 x86_64; do
        swiftc -target "$arch-apple-macosx13.3" -module-cache-path "$cache" "$source" -o "$output.$arch"
    done
    /usr/bin/lipo -create "$output.arm64" "$output.x86_64" -output "$output"
    rm "$output.arm64" "$output.x86_64"
else
    swiftc -module-cache-path "$cache" "$source" -o "$output"
fi
