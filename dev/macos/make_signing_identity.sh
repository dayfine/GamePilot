#!/bin/sh
# Makes a self-signed code-signing identity in the login keychain, so the
# daemon build can sign gamepilot_daemon with it (daemon/CMakeLists.txt,
# GAMEPILOT_CODESIGN_IDENTITY). macOS keys the Camera permission to the
# signature: with one identity the permission is given once and kept across
# rebuilds, where an ad-hoc signature asks again after every build.
#
#   sh dev/macos/make_signing_identity.sh ["GamePilot Local Signing"]
#   export GAMEPILOT_CODESIGN_IDENTITY="GamePilot Local Signing"
#
# The key stays on this Mac, in $GAMEPILOT_SIGNING_DIR (default
# ~/.local/share/gamepilot/codesign) and the login keychain.
set -eu
name=${1:-GamePilot Local Signing}
if security find-identity -p codesigning | grep -q "\"$name\""; then
  echo "make_signing_identity: \"$name\" already in the keychain"
  exit 0
fi
dir=${GAMEPILOT_SIGNING_DIR:-$HOME/.local/share/gamepilot/codesign}
mkdir -p "$dir"
chmod 700 "$dir"
cat > "$dir/cert.cnf" <<CNF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$name
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$dir/key.pem" -out "$dir/cert.pem" -config "$dir/cert.cnf"
chmod 600 "$dir/key.pem"
pass=$(/usr/bin/openssl rand -hex 12)
/usr/bin/openssl pkcs12 -export -inkey "$dir/key.pem" -in "$dir/cert.pem" \
  -out "$dir/id.p12" -passout "pass:$pass" -name "$name"
security import "$dir/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" \
  -P "$pass" -T /usr/bin/codesign
rm -f "$dir/id.p12"
echo "make_signing_identity: made \"$name\"; export GAMEPILOT_CODESIGN_IDENTITY=\"$name\""
