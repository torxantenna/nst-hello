#!/usr/bin/env bash
# Runs the app on an emulated Android 2.1 device shaped like the Nook Simple
# Touch (600x800, 160 dpi, portrait).
#
# Current Android emulators cannot boot Android 2.x images, so this uses the
# emulator from SDK Tools r25.2.5 (2016) and its "classic" engine. It is
# downloaded into build/emulator/, next to the emulated device; nothing in
# your SDK or ~/.android is changed apart from installing SDK packages.
#
# Usage: ./emulator.sh <command>
#   setup        download the old emulator, install SDK packages, create the device
#   start        boot the emulator in the background and wait for Android
#                (set HEADLESS=1 to run without a window)
#   install      build the APK if needed, install it and launch the app
#   screenshot   save the screen as PNG (default build/screenshot.png)
#   stop         shut the emulator down
#   run          setup + start + install + screenshot
#
# Needs: ANDROID_HOME (or ANDROID_SDK_ROOT) pointing at an Android SDK with
# cmdline-tools, plus curl, unzip and python3. Linux x86_64 is tested; macOS
# should work through the Mac download but has not been tried.
#
# The emulator runs stock Android 2.1, not the Nook's firmware: no e-ink
# refresh, no B&N launcher, and no physical page-turn buttons (send their
# key codes with: adb shell input keyevent 92).
set -euo pipefail

usage() {
    sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
}

case "${1:-}" in
    setup|start|install|screenshot|stop|run) ;;
    *) usage; exit 1 ;;
esac

cd "$(dirname "$0")"
PROJECT="$PWD"

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
    echo "error: set ANDROID_HOME to your Android SDK" >&2
    exit 1
fi
SDK="$(cd "$SDK" && pwd)"

EMU_DIR="$PROJECT/build/emulator"
TOOLS="$EMU_DIR/tools"
AVD_HOME="$EMU_DIR/avd"
AVD_NAME=nst
PORT="${EMU_PORT:-5554}"
SERIAL="emulator-$PORT"
ADB="$SDK/platform-tools/adb"
PACKAGE=com.example.nsthello
ACTIVITY=.HelloActivity

case "$(uname -s)" in
    Linux) TOOLS_ZIP=tools_r25.2.5-linux.zip ;;
    Darwin) TOOLS_ZIP=tools_r25.2.5-macosx.zip ;;
    *) echo "error: only Linux and macOS are supported" >&2; exit 1 ;;
esac
TOOLS_URL="https://dl.google.com/android/repository/$TOOLS_ZIP"

find_sdkmanager() {
    local f
    for f in "$SDK"/cmdline-tools/latest/bin/sdkmanager \
             "$SDK"/cmdline-tools/*/bin/sdkmanager; do
        if [ -x "$f" ]; then echo "$f"; return; fi
    done
    command -v sdkmanager || true
}

cmd_setup() {
    if [ ! -f "$SDK/platforms/android-7/images/system.img" ] ||
       [ ! -x "$ADB" ]; then
        local sdkmanager
        sdkmanager="$(find_sdkmanager)"
        if [ -z "$sdkmanager" ]; then
            echo "error: sdkmanager not found; install the Android cmdline-tools" >&2
            exit 1
        fi
        echo "==> Installing platforms;android-7 and platform-tools"
        # The android-7 platform package includes the Android 2.1 system image.
        "$sdkmanager" --sdk_root="$SDK" "platforms;android-7" "platform-tools"
    fi

    if [ ! -x "$TOOLS/emulator" ]; then
        echo "==> Downloading $TOOLS_ZIP (about 280 MB)"
        mkdir -p "$EMU_DIR"
        curl -fL --progress-bar -o "$EMU_DIR/$TOOLS_ZIP" "$TOOLS_URL"
        rm -rf "$TOOLS"
        unzip -q "$EMU_DIR/$TOOLS_ZIP" -d "$EMU_DIR"
        rm "$EMU_DIR/$TOOLS_ZIP"
    fi

    echo "==> Creating the '$AVD_NAME' device in $AVD_HOME"
    mkdir -p "$AVD_HOME/$AVD_NAME.avd"
    cat > "$AVD_HOME/$AVD_NAME.ini" <<EOF
avd.ini.encoding=UTF-8
path=$AVD_HOME/$AVD_NAME.avd
target=android-7
EOF
    cat > "$AVD_HOME/$AVD_NAME.avd/config.ini" <<'EOF'
avd.ini.encoding=UTF-8
abi.type=armeabi
hw.cpu.arch=arm
image.sysdir.1=platforms/android-7/images/
hw.lcd.width=600
hw.lcd.height=800
hw.lcd.density=160
hw.ramSize=256
vm.heapSize=24
hw.keyboard=no
hw.mainKeys=yes
hw.sdCard=no
hw.gpu.enabled=no
disk.dataPartition.size=200M
skin.name=600x800
skin.path=600x800
EOF
}

is_running() {
    "$ADB" devices 2>/dev/null | grep -q "^$SERIAL[[:space:]]"
}

cmd_start() {
    if [ ! -x "$TOOLS/emulator" ] || [ ! -f "$AVD_HOME/$AVD_NAME.ini" ]; then
        cmd_setup
    fi
    "$ADB" start-server >/dev/null 2>&1
    if is_running; then
        echo "==> $SERIAL is already running"
    else
        local window=()
        if [ "${HEADLESS:-0}" = 1 ]; then window=(-no-window); fi
        echo "==> Starting the emulator (log: build/emulator/emulator.log)"
        # The launcher sets up the bundled Qt libraries; classic is the
        # engine that can still boot Android 2.x images.
        ANDROID_SDK_ROOT="$SDK" ANDROID_AVD_HOME="$AVD_HOME" \
            nohup "$TOOLS/emulator" -avd "$AVD_NAME" -engine classic \
            -port "$PORT" ${window[@]+"${window[@]}"} -no-audio -no-boot-anim \
            -no-snapshot -gpu off \
            > "$EMU_DIR/emulator.log" 2>&1 &
    fi

    echo "==> Waiting for Android to boot"
    local i
    for i in $(seq 1 120); do
        if "$ADB" -s "$SERIAL" shell pm path android 2>/dev/null |
                grep -q '^package:'; then
            echo "==> Booted: Android $("$ADB" -s "$SERIAL" shell \
                getprop ro.build.version.release | tr -d '\r')"
            return
        fi
        if ! pgrep -f "emulator.*-avd $AVD_NAME" >/dev/null; then
            echo "error: the emulator exited; see build/emulator/emulator.log" >&2
            exit 1
        fi
        sleep 5
    done
    echo "error: Android did not boot within 10 minutes" >&2
    exit 1
}

cmd_install() {
    if [ ! -f build/nst-hello.apk ]; then
        ./build.sh
    fi
    echo "==> Installing build/nst-hello.apk"
    "$ADB" -s "$SERIAL" install -r build/nst-hello.apk
    # Unlock the screen (MENU), then launch the app.
    "$ADB" -s "$SERIAL" shell input keyevent 82
    "$ADB" -s "$SERIAL" shell am start -n "$PACKAGE/$ACTIVITY"
}

cmd_screenshot() {
    local out="${1:-build/screenshot.png}"
    local serial="$SERIAL"
    mkdir -p "$(dirname "$out")"
    # Android 2.1 has no screencap command, so read the screen through adbd's
    # "framebuffer:" service (what the old DDMS did) and write a PNG.
    sleep 1
    python3 -I - "$serial" "$out" <<'PY'
import socket, struct, sys, zlib

serial, out = sys.argv[1], sys.argv[2]

def request(sock, msg):
    data = msg.encode()
    sock.sendall(b"%04x" % len(data) + data)
    status = sock.recv(4)
    if status != b"OKAY":
        raise SystemExit("adb refused %r: %r" % (msg, status))

def read_exact(sock, n):
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(min(n - len(buf), 65536))
        if not chunk:
            raise SystemExit("adb closed the connection early")
        buf += chunk
    return bytes(buf)

sock = socket.create_connection(("127.0.0.1", 5037))
request(sock, "host:transport:" + serial)
request(sock, "framebuffer:")
version = struct.unpack("<I", read_exact(sock, 4))[0]
if version != 1:
    raise SystemExit("unsupported framebuffer header version %d" % version)
(bpp, size, width, height, r_off, r_len, b_off, b_len,
 g_off, g_len, a_off, a_len) = struct.unpack("<12I", read_exact(sock, 48))
pixels = read_exact(sock, size)
sock.close()

step = bpp // 8
if step not in (2, 4):
    raise SystemExit("unsupported pixel depth %d" % bpp)

def channel(value, off, length):
    v = (value >> off) & ((1 << length) - 1)
    return v * 255 // ((1 << length) - 1) if length else 0

rows = bytearray()
for y in range(height):
    rows.append(0)  # PNG filter: none
    base = y * width * step
    for x in range(width):
        i = base + x * step
        v = int.from_bytes(pixels[i:i + step], "little")
        rows += bytes((channel(v, r_off, r_len),
                       channel(v, g_off, g_len),
                       channel(v, b_off, b_len)))

def chunk(kind, data):
    body = kind + data
    return (struct.pack(">I", len(data)) + body +
            struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF))

with open(out, "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n")
    f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
    f.write(chunk(b"IDAT", zlib.compress(bytes(rows), 9)))
    f.write(chunk(b"IEND", b""))
print("==> Saved %s (%dx%d)" % (out, width, height))
PY
}

cmd_stop() {
    if is_running; then
        echo "==> Stopping $SERIAL"
        "$ADB" -s "$SERIAL" emu kill >/dev/null
    else
        echo "==> $SERIAL is not running"
    fi
}

case "${1:-}" in
    setup) cmd_setup ;;
    start) cmd_start ;;
    install) cmd_install ;;
    screenshot) cmd_screenshot "${2:-}" ;;
    stop) cmd_stop ;;
    run) cmd_setup; cmd_start; cmd_install; sleep 5; cmd_screenshot ;;
esac
