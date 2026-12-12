#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
: "${SDK:=$PWD/../ooonana-keyboard-port/.tools/sdk}"
: "${JAVAC:=$PWD/../ooonana-keyboard-port/.tools/bin/javac}"
: "${SMALI_JARS:=$PWD/../veradroid-en/audit/tools/*}"
: "${CANDIDATE_BAR:=$PWD/../../android/packages/VeraIME/src/com/veradroid/ime/CandidateBar.java}"
: "${KEYGRID:=$PWD/../veradroid-en/upstream/android/packages/VeraIME/src/com/veradroid/ime/KeyGrid.java}"
mkdir -p build/{classes,dex,helpers,tests}
jar="$SDK/platforms/android-25/android.jar"
"$JAVAC" -encoding UTF-8 -source 8 -target 8 -d build/tests src/com/veradroid/ime/OoonanaKeyMetrics.java "$KEYGRID" tests/KeyFaceTest.java
java -cp build/tests com.veradroid.ime.KeyFaceTest
"$JAVAC" -encoding UTF-8 -source 8 -target 8 -cp "$jar" -d build/classes src/com/veradroid/ime/*.java "$CANDIDATE_BAR"
"$SDK/build-tools/34.0.0/d8" --min-api 25 --lib "$jar" --output build/dex build/classes/com/veradroid/ime/*.class
java -cp "$SMALI_JARS" org.jf.baksmali.Main disassemble --api 25 -o build/helpers build/dex/classes.dex
