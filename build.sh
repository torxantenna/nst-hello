#!/usr/bin/env bash
# Builds build/nst-hello.apk for the Nook Simple Touch (Android 2.1, API 7),
# plus build/nst-hello-unsigned.apk for signing elsewhere (as CI does).
#
# The Android Gradle plugin no longer supports minSdkVersion 7, so this
# drives the SDK tools directly: aapt -> javac -> d8 -> zipalign -> apksigner.
#
# Needs: a JDK (11+), and an Android SDK with
#   build-tools (any recent version; 35.0.0 is tested) and platforms;android-7
# Set ANDROID_HOME (or ANDROID_SDK_ROOT) to the SDK. Optional overrides:
#   BUILD_TOOLS_VERSION  e.g. 35.0.0 (default: newest installed)
#   PLATFORM             e.g. android-7 (default)
#   KEYSTORE, KEY_ALIAS, KEY_PASS  (default: a debug key made on first build)
set -euo pipefail

cd "$(dirname "$0")"

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    echo "error: set ANDROID_HOME to your Android SDK" >&2
    exit 1
fi

if [ -z "${BUILD_TOOLS_VERSION:-}" ]; then
    BUILD_TOOLS_VERSION="$(ls "$SDK/build-tools" 2>/dev/null | sort -V | tail -n 1)"
fi
BT="$SDK/build-tools/$BUILD_TOOLS_VERSION"
PLATFORM="${PLATFORM:-android-7}"
ANDROID_JAR="$SDK/platforms/$PLATFORM/android.jar"

for f in "$BT/aapt" "$BT/d8" "$BT/zipalign" "$BT/apksigner" "$ANDROID_JAR"; do
    if [ ! -e "$f" ]; then
        echo "error: missing $f" >&2
        echo "install with: sdkmanager \"build-tools;35.0.0\" \"platforms;android-7\"" >&2
        exit 1
    fi
done

OUT=build
KEYSTORE="${KEYSTORE:-$OUT/debug.keystore}"
KEY_ALIAS="${KEY_ALIAS:-androiddebugkey}"
KEY_PASS="${KEY_PASS:-android}"
# Passwords reach keytool and apksigner through the environment, not the
# command line, where other users of the machine could read them.
export KEY_PASS

rm -rf "$OUT/gen" "$OUT/classes" "$OUT/dex" "$OUT"/*.apk
mkdir -p "$OUT/gen" "$OUT/classes" "$OUT/dex"

echo "==> Compiling resources and generating R.java"
"$BT/aapt" package -f -m \
    -M AndroidManifest.xml \
    -S res \
    -I "$ANDROID_JAR" \
    -J "$OUT/gen" \
    -F "$OUT/unsigned.apk"

echo "==> Compiling Java"
# Java 8 bytecode; d8 turns it into dex that Dalvik on Android 2.1 can run.
find src "$OUT/gen" -name '*.java' > "$OUT/sources.txt"
javac -nowarn -Xlint:-options \
    -source 8 -target 8 \
    -encoding UTF-8 \
    -bootclasspath "$ANDROID_JAR" \
    -d "$OUT/classes" \
    @"$OUT/sources.txt"

echo "==> Dexing"
"$BT/d8" --release --min-api 7 \
    --lib "$ANDROID_JAR" \
    --output "$OUT/dex" \
    $(find "$OUT/classes" -name '*.class')

echo "==> Packaging"
# aapt stores the path as given, so add classes.dex from its own folder.
(cd "$OUT/dex" && "$BT/aapt" add ../unsigned.apk classes.dex >/dev/null)
"$BT/zipalign" -f 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"

if [ ! -f "$KEYSTORE" ]; then
    echo "==> Creating debug keystore $KEYSTORE"
    keytool -genkeypair -noprompt \
        -keystore "$KEYSTORE" -storepass:env KEY_PASS \
        -alias "$KEY_ALIAS" -keypass:env KEY_PASS \
        -keyalg RSA -keysize 2048 -sigalg SHA1withRSA -validity 10000 \
        -dname "CN=Android Debug,O=Android,C=US"
fi

echo "==> Signing"
# Android 2.1 only understands v1 (JAR) signatures with SHA-1 digests
# (hence also the SHA1withRSA key above);
# --min-sdk-version 7 makes apksigner choose those.
"$BT/apksigner" sign \
    --min-sdk-version 7 \
    --v1-signing-enabled true \
    --v2-signing-enabled false \
    --v3-signing-enabled false \
    --ks "$KEYSTORE" --ks-key-alias "$KEY_ALIAS" \
    --ks-pass env:KEY_PASS --key-pass env:KEY_PASS \
    --out "$OUT/nst-hello.apk" \
    "$OUT/aligned.apk"

mv "$OUT/aligned.apk" "$OUT/nst-hello-unsigned.apk"
rm -f "$OUT/unsigned.apk" "$OUT/nst-hello.apk.idsig"
echo "==> Built $OUT/nst-hello.apk (and $OUT/nst-hello-unsigned.apk)"
