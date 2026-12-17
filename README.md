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
emulator.sh                                 runs it on an emulated Android 2.1
.github/workflows/build.yml                 CI: builds every push, signs builds of main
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
and `KEY_PASS` (the password is passed to the signing tools through the
environment, never on their command line). The script also leaves an unsigned
copy, `build/nst-hello-unsigned.apk`, for signing elsewhere.

Notes on compatibility choices:

- Java is compiled against the API 7 `android.jar`, so using a newer API is a
  compile error.
- `d8 --min-api 7` produces dex format 035, which Dalvik on Android 2.1 runs.
- The APK is signed with the v1 (JAR) scheme only, with SHA-1 digests and a
  SHA1withRSA certificate: Android 2.1 does not understand anything newer.

## Running in an emulator

`emulator.sh` runs the app on an emulated Android 2.1 device with the Nook's
600×800 screen at 160 dpi. Current Android emulators can't boot Android 2.x,
so the script downloads the emulator from SDK Tools r25.2.5 (2016, about
280 MB) into `build/emulator/` and uses its older "classic" engine. It also
installs `platforms;android-7` (which contains the Android 2.1 system image)
and `platform-tools` if they are missing.

Build, boot, install, launch and take a screenshot in one go:

```bash
ANDROID_HOME=/path/to/android-sdk ./emulator.sh run
```

The steps are also available separately: `setup`, `start`, `install`,
`screenshot [file.png]` and `stop`. Set `HEADLESS=1` to run without a window.
It needs `curl`, `unzip` and `python3`; it has been tested on Linux x86_64 and
should work on macOS but hasn't been tried there.

To press the page-turn buttons, send their key codes:

```bash
adb -s emulator-5554 shell input keyevent 92
```

The emulator runs stock Android 2.1, not the Nook's firmware, so it shows no
e-ink refresh and doesn't prove the real buttons send these key codes. Use it
to check that the app installs, starts and lays out correctly.

## Release signing (CI)

Android only installs an update over an existing copy when both are signed
with the same key (see [Signing](#signing) below). Builds made in a
fresh checkout, by you or by an AI agent, each get their own throwaway key,
so copies meant for your Nook are signed in GitHub Actions instead, with a
key nobody working on the code needs to see.

`.github/workflows/build.yml` does this:

- **Every push**, on any branch: builds the app and uploads two artifacts,
  `nst-hello-test-key` (signed with a throwaway key; fine for trying out) and
  `nst-hello-unsigned`.
- **Pushes to `main` only**: a second job, `sign`, signs the unsigned APK with
  the release key from the `release` environment and uploads
  `nst-hello-signed`. It checks out no code, so the key never meets the build
  scripts. The run's summary shows the certificate's SHA-256 fingerprint.

### One-time set-up

Do this on your own computer and in GitHub's web settings. The key should
never be committed, pasted into a chat, or handed to an agent.

1. **Make the release key.** `keytool` asks for a password; choose a strong
   one.

   ```bash
   keytool -genkeypair -keystore nst-release.keystore -alias nsthello -keyalg RSA -keysize 2048 -sigalg SHA1withRSA -validity 10000 -dname "CN=NST Hello"
   ```

   **Back up `nst-release.keystore` and its password.** If they are lost, no
   future build can update copies already installed.

2. **Create the `release` environment** in the repository's *Settings >
   Environments > New environment*, and name it `release`. Under *Deployment
   branches and tags*, choose *Selected branches and tags* and add `main`.
   Do this before anything is merged into `main`: GitHub would otherwise
   create the environment itself, without that rule.

   The rule is what keeps the key safe. Anyone who can push a branch can edit
   the workflow on it; without the rule, an edited workflow could read the
   secrets. With it, only code that has been merged into `main` can.

3. **Add three environment secrets** to `release` (not repository secrets,
   which every branch can read): `KEYSTORE_BASE64`, `KEY_ALIAS` (`nsthello`)
   and `KEY_PASSWORD`. In the web settings, paste the output of
   `base64 -w0 nst-release.keystore` (on macOS: `base64 -i nst-release.keystore`)
   as `KEYSTORE_BASE64`. Or with the GitHub CLI:

   ```bash
   base64 -w0 nst-release.keystore | gh secret set KEYSTORE_BASE64 --env release
   ```

   ```bash
   gh secret set KEY_ALIAS --env release --body nsthello
   ```

   ```bash
   gh secret set KEY_PASSWORD --env release
   ```

   The last one prompts for the password, so it stays out of your shell
   history.

4. **Protect `main`** (recommended): in *Settings > Rules > Rulesets*, require
   a pull request before merging into `main`. Otherwise anyone with push
   access, an agent included, could push a changed workflow straight to
   `main` and reach the key.

### Getting a signed build

Open the repository's *Actions* tab, pick a run of the *Build* workflow on
`main`, and download `nst-hello-signed` from its *Artifacts*. GitHub delivers
it as a zip containing `nst-hello.apk`. The first time, uninstall any copy
that was signed with another key:

```bash
adb uninstall com.example.nsthello
```

To sign on your own computer with the same key instead, read the password
into a variable (so it isn't saved in your shell history), then build:

```bash
read -rsp 'Key password: ' KEY_PASS && export KEY_PASS
```

```bash
KEYSTORE=nst-release.keystore KEY_ALIAS=nsthello ./build.sh
```

### Signing

Every APK must be signed, and Android 2.1 checks the signature on install.
Once an app is installed, Android only accepts an update signed with the same
key; with another key, install fails with
`INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES` until the old copy (and its
data) is uninstalled. Keys are generated randomly, so knowing a keystore's
password doesn't let anyone recreate the key without the file itself.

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
