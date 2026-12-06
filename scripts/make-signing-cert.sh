#!/bin/zsh
# One-time: create a self-signed code-signing identity "DJIFlow Local Signing" in your login keychain.
# install.sh signs with it, so macOS keeps DJIFlow's Accessibility permission across rebuilds.
# The first signing may ask for your login password — choose "Always Allow".
set -e
NAME="DJIFlow Local Signing"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then echo "\"$NAME\" already exists."; exit 0; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/c.cnf" <<EOF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
basicConstraints=critical,CA:false
EOF
PASS=$(openssl rand -hex 16)
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/k.pem" -out "$T/c.pem" -days 7300 -config "$T/c.cnf" 2>/dev/null
openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -out "$T/id.p12" -passout "pass:$PASS" -name "$NAME" 2>/dev/null \
  || openssl pkcs12 -export -legacy -inkey "$T/k.pem" -in "$T/c.pem" -out "$T/id.p12" -passout "pass:$PASS" -name "$NAME"
security import "$T/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -T /usr/bin/codesign
echo "Created \"$NAME\". Now run ./install.sh"
