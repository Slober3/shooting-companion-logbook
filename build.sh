#!/usr/bin/env bash
# Offline build. Set ANDROID_HOME to an existing Android SDK.
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_HOME:?Set ANDROID_HOME to the Android SDK}"
BT="${BUILD_TOOLS:-$ANDROID_HOME/build-tools/36.0.0}"
if [[ ! -x "$BT/aapt2" ]]; then
  BT=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
fi
JAR="$ANDROID_HOME/platforms/android-36/android.jar"
test -f "$JAR" && test -x "$BT/aapt2" || { echo 'Android SDK platform 36 + Build Tools needed' >&2; exit 1; }
umask 077
mkdir -p build
out=$(mktemp -d "$PWD/build/tmp.XXXXXXXX")
mkdir -p "$out"/{classes,gen,dex}
source ./signing.sh
"$BT/aapt2" compile --dir app/res -o "$out/resources.zip"
"$BT/aapt2" link -I "$JAR" -o "$out/base.apk" --manifest app/AndroidManifest.xml --java "$out/gen" "$out/resources.zip"
mapfile -d '' -t sources < <(find app/src "$out/gen" -name '*.java' -print0 | LC_ALL=C sort -z)
javac -encoding UTF-8 --release 17 -g:source,lines -classpath "$JAR" -d "$out/classes" "${sources[@]}"
jar --create --file "$out/classes.jar" -C "$out/classes" .
"$BT/d8" --release --min-api 28 --lib "$JAR" --output "$out/dex" "$out/classes.jar"
(cd "$out/dex" && zip -q -X ../base.apk classes*.dex)
"$BT/zipalign" -f -p 4 "$out/base.apk" "$out/aligned.apk"
"$BT/apksigner" sign --ks "$key" --ks-key-alias localtest --ks-pass env:SC_KEYPASS --key-pass env:SC_KEYPASS \
   --v4-signing-enabled false --out "$out/signed.apk" "$out/aligned.apk"
"$BT/apksigner" verify --verbose --print-certs "$out/signed.apk"
"$BT/zipalign" -c -p 4 "$out/signed.apk"
"$BT/aapt2" dump badging "$out/signed.apk" > "$out/badging.txt"
grep -E '^(package:|launchable-activity:|minSdkVersion:|sdkVersion:|targetSdkVersion:|uses-permission:)' "$out/badging.txt"
version=$(sed -n "s/.*versionName='\([^']*\)'.*/\1/p" "$out/badging.txt" | head -1)
test -n "$version"
apk="build/Scorelog-$version.apk"
cp "$out/signed.apk" "$apk"
sha256sum "$apk"
