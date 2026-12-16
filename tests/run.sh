#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/unit
javac --release 17 -encoding UTF-8 -d build/unit app/src/org/scorelog/manual/{TargetGeometry,ClusterAnalyzer,Logbook,Ledger,BoxReport,Journal}.java tests/LogbookTest.java tests/GeometryAndClusterTest.java
java -cp build/unit org.scorelog.manual.LogbookTest
java -cp build/unit org.scorelog.manual.GeometryAndClusterTest
