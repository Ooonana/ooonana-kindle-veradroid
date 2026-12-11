#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
: "${SDK:=$PWD/../ooonana-keyboard-port/.tools/sdk}"
: "${JAVAC:=$PWD/../ooonana-keyboard-port/.tools/bin/javac}"
: "${SMALI_JARS:=$PWD/../veradroid-en/audit/tools/*}"
mkdir -p build/{classes,dex,helpers,tests}
sdk25="$SDK/platforms/android-25/android.jar"
bt="$SDK/build-tools/34.0.0"
"$JAVAC" -source 8 -target 8 -d build/tests src/com/veradroid/home/OoonanaGridPolicy.java tests/GridPolicyTest.java
java -cp build/tests com.veradroid.home.GridPolicyTest
"$JAVAC" -source 8 -target 8 -classpath "$sdk25" -d build/classes $(find src stubs -name '*.java')
"$bt/d8" --min-api 25 --lib "$sdk25" --classpath build/classes --output build/dex build/classes/com/veradroid/home/OoonanaGrid*.class
java -cp "$SMALI_JARS" org.jf.baksmali.Main disassemble --api 25 -o build/helpers build/dex/classes.dex
