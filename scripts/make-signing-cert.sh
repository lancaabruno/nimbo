#!/bin/bash
# Uso: ./scripts/make-signing-cert.sh [arquivo.p12]
# Cria (uma vez por Mac) o certificado autoassinado "Nimbo Signing" no chaveiro de login, usado
# pelo build.sh. Com uma assinatura estável, o macOS mantém a permissão de Acessibilidade entre
# builds e atualizações; com assinatura ad-hoc, cada build novo perde a permissão.
# Com um .p12 (exportado do Acesso às Chaves em outro Mac), importa o mesmo certificado em vez
# de criar outro: as releases precisam vir sempre do mesmo certificado.
set -euo pipefail
name="Nimbo Signing"
keychain="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$name" "$keychain" >/dev/null 2>&1; then
    echo "O certificado \"$name\" já está no chaveiro."
    exit 0
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/nimbo-cert.XXXXXX")"
trap 'rm -rf "$work"' EXIT

if [[ $# -ge 1 ]]; then
    read -r -s -p "Senha do $1: " password; echo
    security import "$1" -k "$keychain" -P "$password" -T /usr/bin/codesign
    echo "Certificado \"$name\" importado."
    exit 0
fi

cat > "$work/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

# LibreSSL do sistema: gera um .p12 que o `security import` aceita.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -sha256 \
    -config "$work/cert.cnf" -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
password="$(/usr/bin/openssl rand -hex 16)"
/usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -name "$name" \
    -out "$work/cert.p12" -passout "pass:$password"
# -T: o codesign usa a chave sem pedir autorização a cada build.
security import "$work/cert.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign

echo "Certificado \"$name\" criado no chaveiro de login (válido por 10 anos)."
echo "Guarde uma cópia: Acesso às Chaves → Meus Certificados → \"$name\" → Exportar (.p12)."
echo "Perder o certificado faz cada usuário dar a permissão de Acessibilidade de novo uma vez."
