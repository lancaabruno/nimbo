#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
configuration="${1:-release}"
if [[ "$configuration" != debug && "$configuration" != release ]]; then
    echo "Uso: ./scripts/build.sh [debug|release]" >&2
    exit 1
fi
swift build -c "$configuration"
binary_dir="$(swift build -c "$configuration" --show-bin-path)"
mkdir -p dist
# Sign outside iCloud/File Provider folders, which may attach FinderInfo to app bundles.
staging="$(mktemp -d "${TMPDIR:-/tmp}/nimbo-build.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
app_path="$staging/Nimbo.app"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
cp -X "$binary_dir/Nimbo" "$app_path/Contents/MacOS/Nimbo"
cp -X Resources/Info.plist "$app_path/Contents/Info.plist"
# Commit de origem: o Nimbo compara com o último build da main para oferecer atualização.
if commit="$(git rev-parse HEAD 2>/dev/null)"; then
    /usr/libexec/PlistBuddy -c "Add :NimboCommit string $commit" "$app_path/Contents/Info.plist"
fi
swift scripts/make-icon.swift "$PWD/dist"
iconutil -c icns dist/Nimbo.iconset -o "$app_path/Contents/Resources/Nimbo.icns"
codesign --force --sign - "$app_path"
codesign --verify --strict --verbose=2 "$app_path"
# Archive the clean, signed bundle before File Provider can attach Finder metadata.
ditto -c -k --norsrc --keepParent "$app_path" "$PWD/dist/Nimbo.zip"
rm -rf "$PWD/dist/Nimbo.app"
mv "$app_path" "$PWD/dist/Nimbo.app"
echo "App criado: $PWD/dist/Nimbo.app"
echo "Pacote para instalar: $PWD/dist/Nimbo.zip"
