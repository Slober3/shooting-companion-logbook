#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_HOME:?Set ANDROID_HOME}"
tools="$ANDROID_HOME/build-tools/36.0.0"
apk=build/Scorelog-Klassiek-1.0.0.apk
[[ -s "$apk" && ! -L "$apk" ]]
"$tools/apksigner" verify --min-sdk-version 28 --verbose "$apk"
"$tools/zipalign" -c -p 4 "$apk"
badging=$("$tools/aapt2" dump badging "$apk")
for text in "package: name='org.scorelog.klassiek' versionCode='1' versionName='1.0.0'" \
            "application-label:'Scorelog Klassiek'" "minSdkVersion:'28'" "targetSdkVersion:'36'" \
            "launchable-activity: name='org.scorelog.klassiek.MainActivity'"; do
  grep -Fq "$text" <<<"$badging"
done
if grep -q 'uses-permission' <<<"$badging"; then echo 'Onverwachte appmachtiging' >&2; exit 1; fi
# Only the offline logbook and Android's generated resource classes belong in this APK.
python3 - "$tools/dexdump" "$apk" <<'PY'
from pathlib import Path
from subprocess import check_output
from zipfile import ZipFile
import re, sys
tool, apk = sys.argv[1:]
expected = {"Archive", "Ledger", "Logbook", "MainActivity", "Paper", "ScoreSheet", "Ui"}
if {p.stem for p in Path("app/src").rglob("*.java")} != expected:
    raise SystemExit("Controleer de bronbestanden")
with ZipFile(apk) as z:
    if [n for n in z.namelist() if n.endswith(".dex")] != ["classes.dex"]:
        raise SystemExit("Onverwacht dex-bestand")
    if any(n.startswith(("lib/", "assets/")) for n in z.namelist()):
        raise SystemExit("Onverwachte inhoud")
data = check_output([tool, apk]).decode("utf-8", "replace")
names = set(re.findall(r"Class descriptor\s*:\s*'L([^;]+);'", data))
base = "org/scorelog/klassiek/"
classes = {n[len(base):].split("$")[0] for n in names if n.startswith(base)}
if not names or not all(n.startswith(base) for n in names) or classes - {"R"} != expected:
    raise SystemExit("Onverwachte APK-klassen: " + str(sorted(names)))
print("Gecontroleerd:", ", ".join(sorted(classes)))
PY
cd build
sha256sum "${apk##*/}" > "${apk##*/}.sha256"
sha256sum -c "${apk##*/}.sha256"
