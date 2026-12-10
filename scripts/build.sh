#!/bin/bash
# Uso: ./scripts/build.sh [debug|release] [--no-install]
# Gera dist/Nimbo.zip e instala/reabre o app em /Applications/Nimbo.app (uma cópia só).
set -euo pipefail
cd "$(dirname "$0")/.."
configuration=release
install=1
for arg in "$@"; do
    case "$arg" in
        debug|release) configuration="$arg" ;;
        --no-install) install=0 ;;
        *) echo "Uso: ./scripts/build.sh [debug|release] [--no-install]" >&2; exit 1 ;;
    esac
done

# Versão: NIMBO_VERSION (usada pelo release.sh), senão a última tag vX.Y.Z, senão o Info.plist.
version="${NIMBO_VERSION:-}"
if [[ -z "$version" ]]; then
    version="$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
    version="${version#v}"
fi
[[ -n "$version" ]] || version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
build_number="$(git rev-list --count HEAD 2>/dev/null || plutil -extract CFBundleVersion raw Resources/Info.plist)"

swift build -c "$configuration"
binary_dir="$(swift build -c "$configuration" --show-bin-path)"
mkdir -p dist
# Assina fora de pastas do iCloud/File Provider, que anexam FinderInfo e criam cópias "Nimbo 2.app".
staging="$(mktemp -d "${TMPDIR:-/tmp}/nimbo-build.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
app_path="$staging/Nimbo.app"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
cp -X "$binary_dir/Nimbo" "$app_path/Contents/MacOS/Nimbo"
cp -X Resources/Info.plist "$app_path/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$app_path/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$build_number" "$app_path/Contents/Info.plist"
swift scripts/make-icon.swift "$PWD/dist"
iconutil -c icns dist/Nimbo.iconset -o "$app_path/Contents/Resources/Nimbo.icns"
# Assinatura estável ("Nimbo Signing", criada pelo make-signing-cert.sh): o macOS mantém a
# permissão de Acessibilidade entre builds. Ad-hoc só como reserva, e o release.sh não aceita.
# Hardened runtime: bloqueia injeção de código no app; cada acesso protegido que o app usa
# (Agenda, Automação, áudio) está declarado em Resources/Nimbo.entitlements.
sign_identity="Nimbo Signing"
sign_options=(--force --options runtime --entitlements Resources/Nimbo.entitlements)
if security find-certificate -c "$sign_identity" >/dev/null 2>&1; then
    codesign "${sign_options[@]}" --sign "$sign_identity" "$app_path"
elif [[ -n "${NIMBO_REQUIRE_SIGNING:-}" ]]; then
    echo "build: falta o certificado \"$sign_identity\" (./scripts/make-signing-cert.sh)" >&2
    exit 1
else
    echo "build: sem o certificado \"$sign_identity\", assinando ad-hoc: a Acessibilidade vai precisar ser dada de novo." >&2
    echo "build: rode ./scripts/make-signing-cert.sh uma vez para manter a permissão entre builds." >&2
    codesign "${sign_options[@]}" --sign - "$app_path"
fi
codesign --verify --strict --verbose=2 "$app_path"
# Empacota o bundle limpo e assinado antes que o File Provider anexe metadados.
rm -f "$PWD/dist/Nimbo.zip"
ditto -c -k --norsrc --keepParent "$app_path" "$PWD/dist/Nimbo.zip"
echo "Nimbo $version ($build_number) · pacote: $PWD/dist/Nimbo.zip"

if [[ $install == 1 ]]; then
    target=/Applications/Nimbo.app
    was_running=0
    if pgrep -x Nimbo >/dev/null; then
        was_running=1
        osascript -e 'tell application id "com.lancaabruno.nimbo" to quit' >/dev/null 2>&1 || true
        for _ in {1..25}; do pgrep -x Nimbo >/dev/null || break; sleep 0.2; done
        pkill -x Nimbo 2>/dev/null || true
    fi
    rm -rf "$target"
    ditto "$app_path" "$target"
    echo "Instalado: $target"
    if [[ $was_running == 1 ]]; then open "$target"; echo "Nimbo reaberto."; fi
fi
