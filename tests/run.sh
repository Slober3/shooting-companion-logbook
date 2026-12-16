#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
out=$(mktemp -d "$PWD/build/test.XXXXXXXX")
src=app/src/org/scorelog/klassiek
javac --release 17 -encoding UTF-8 -d "$out" "$src/Logbook.java" "$src/Ledger.java" tests/LogbookTest.java
java -cp "$out" org.scorelog.klassiek.LogbookTest
