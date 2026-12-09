#!/bin/bash
# Uso: ./scripts/release.sh 0.4.0
# Testa, compila, cria a tag v0.4.0 no commit atual da main e publica a release no GitHub com
# o Nimbo.zip. Os Nimbos instalados encontram a versão nova em Ajustes → Atualizações.
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-}"
fail() { echo "release: $*" >&2; exit 1; }

[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "informe a versão, ex.: ./scripts/release.sh 0.4.0"
command -v gh >/dev/null || fail "precisa do GitHub CLI (brew install gh)"
[[ "$(git branch --show-current)" == main ]] || fail "rode na branch main"
[[ -z "$(git status --porcelain)" ]] || fail "há alterações não commitadas"
git fetch --quiet --tags origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "a main local difere da origin/main (git pull)"
git rev-parse -q --verify "refs/tags/v$version" >/dev/null && fail "a tag v$version já existe"

latest="$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
if [[ -n "$latest" ]]; then
    newest="$(printf '%s\n%s\n' "${latest#v}" "$version" | sort -V | tail -1)"
    [[ "$newest" == "$version" && "${latest#v}" != "$version" ]] || fail "v$version não é mais nova que $latest"
fi

swift test
NIMBO_REQUIRE_SIGNING=1 NIMBO_VERSION="$version" ./scripts/build.sh release --no-install

git tag -a "v$version" -m "Nimbo $version"
git push origin "v$version"
gh release create "v$version" dist/Nimbo.zip --verify-tag --title "Nimbo $version" --generate-notes
echo "Release v$version publicada."
