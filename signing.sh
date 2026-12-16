#!/usr/bin/env bash
# Disposable local signing for an offline test build.
umask 077
key="$PWD/build/local-test.p12"
secret="$PWD/build/local-test.pass"
if [[ ! -e "$key" && ! -e "$secret" ]]; then
  python3 - "$secret" <<'PY'
import secrets, sys
with open(sys.argv[1], "x") as f:
  f.write(secrets.token_hex(32)+"\n")
PY
  export SC_KEYPASS="$(<"$secret")"
  keytool -genkeypair -alias localtest -keystore "$key" -storetype PKCS12 \
    -storepass:env SC_KEYPASS -keypass:env SC_KEYPASS -keyalg RSA -keysize 3072 \
    -validity 3650 -dname 'CN=Lokale emulatortest' -noprompt
fi
if [[ ! -s "$key" || ! -s "$secret" ]]; then
  echo "Incomplete local test credentials. Build in a fresh source copy." >&2
  exit 1
fi
export SC_KEYPASS="$(<"$secret")"
unset secret
