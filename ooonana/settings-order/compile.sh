#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
: "${SDK:=$PWD/../ooonana-keyboard-port/.tools/sdk}"
: "${JAVAC:=$PWD/../ooonana-keyboard-port/.tools/bin/javac}"
: "${SMALI_JARS:=$PWD/../veradroid-en/audit/tools/*}"
mkdir -p build/{classes,dex,helpers,tests}
jar="$SDK/platforms/android-25/android.jar"
"$JAVAC" -source 8 -target 8 -d build/tests src/com/veradroid/home/OoonanaSettingsOrder.java tests/SettingsOrderTest.java
java -cp build/tests com.veradroid.home.SettingsOrderTest
"$JAVAC" -source 8 -target 8 -classpath "$jar" -d build/classes src/com/veradroid/home/*.java stubs/com/veradroid/home/*.java
"$SDK/build-tools/34.0.0/d8" --min-api 25 --lib "$jar" --classpath build/classes --output build/dex build/classes/com/veradroid/home/OoonanaSettings*.class
java -cp "$SMALI_JARS" org.jf.baksmali.Main disassemble --api 25 -o build/helpers build/dex/classes.dex
