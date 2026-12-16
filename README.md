# nst-hello

A minimal Hello World Android app for the **Barnes & Noble Nook Simple Touch**
(NST), which runs Android 2.1 (Eclair, API level 7) on a 600×800 e-ink screen.

The app shows "Hello, World!" in large black-on-white text, a **Tap me**
button with a counter, and a **Close** button (the NST has no hardware Back
key). The four side page-turn buttons also bump the counter.

## Project layout

```
AndroidManifest.xml                         minSdk/targetSdk 7, portrait, no title bar
res/layout/main.xml                         the screen
res/values/strings.xml                      text
src/com/example/nsthello/HelloActivity.java the activity
build.sh                                    builds build/nst-hello.apk
```

## Building

The Android Gradle plugin no longer supports API 7, so `build.sh` calls the
SDK tools directly (`aapt` → `javac` → `d8` → `zipalign` → `apksigner`).

You need a JDK (11 or newer) and the Android SDK command-line tools. Install
the two SDK packages:

```bash
sdkmanager "build-tools;35.0.0" "platforms;android-7"
```

Then build:

```bash
ANDROID_HOME=/path/to/android-sdk ./build.sh
```

The output is `build/nst-hello.apk`. On the first build the script makes a
debug key in `build/debug.keystore`; keep it if you want to install updates
over an existing copy. To sign with your own key, set `KEYSTORE`, `KEY_ALIAS`
and `KEY_PASS`.

Notes on compatibility choices:

- Java is compiled against the API 7 `android.jar`, so using a newer API is a
  compile error.
- `d8 --min-api 7` produces dex format 035, which Dalvik on Android 2.1 runs.
- The APK is signed with the v1 (JAR) scheme only, with SHA-1 digests and a
  SHA1withRSA certificate: Android 2.1 does not understand anything newer.

## Installing on the Nook

The stock NST firmware does not let you sideload apps, so the device needs to
be rooted (for example with NookManager) with ADB enabled. Then:

```bash
adb connect <nook-ip-address>:5555
```

```bash
adb install -r build/nst-hello.apk
```

Launch **NST Hello** from your launcher, or with:

```bash
adb shell am start -n com.example.nsthello/.HelloActivity
```
