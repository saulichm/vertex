#!/usr/bin/env bash
# Builds the Android app and installs it on the connected phone.
#
#   scripts/install_android.sh            # build release, install, launch
#   scripts/install_android.sh --debug    # debug APK (faster, for trying out)
#   scripts/install_android.sh --no-launch
#
# With several devices: ANDROID_SERIAL=<id> scripts/install_android.sh
#
# Requirement: connect the phone via USB, enable USB debugging and, if
# asked, confirm the authorization on the phone.
set -euo pipefail

MODE="release"
LAUNCH=1

usage() {
  sed -n '2,11p' "$0"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --debug) MODE="debug" ;;
    --release) MODE="release" ;;
    --no-launch) LAUNCH=0 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Add known SDK locations (if not in PATH).
if ! command -v flutter >/dev/null 2>&1; then
  FLUTTER_HOME="${FLUTTER_HOME:-$HOME/.local/share/sdk/flutter}"
  [ -x "$FLUTTER_HOME/bin/flutter" ] && export PATH="$FLUTTER_HOME/bin:$PATH"
fi
if ! command -v adb >/dev/null 2>&1; then
  ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
  [ -x "$ANDROID_HOME/platform-tools/adb" ] && \
    export PATH="$ANDROID_HOME/platform-tools:$PATH"
fi

for cmd in flutter adb; do
  if ! command -v "$cmd" >/dev/null; then
    echo "ERROR: '$cmd' not found." >&2
    echo "  flutter: ${FLUTTER_HOME:-$HOME/.local/share/sdk/flutter}/bin" >&2
    echo "  adb:     ${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools" >&2
    exit 1
  fi
done

# --- Check the device (before the build, so we do not build in vain) ---
mapfile -t DEVICES < <(adb devices | awk 'NR>1 && $2=="device" {print $1}')
if [ -z "${ANDROID_SERIAL:-}" ]; then
  if [ "${#DEVICES[@]}" -eq 0 ]; then
    echo "ERROR: no Android device found." >&2
    adb devices >&2
    echo "" >&2
    echo "  1. Connect the phone via USB," >&2
    echo "  2. enable USB debugging (developer options)," >&2
    echo "  3. confirm the authorization on the phone." >&2
    exit 1
  fi
  if [ "${#DEVICES[@]}" -gt 1 ]; then
    echo "ERROR: several devices (${DEVICES[*]})." >&2
    echo "  Choose with: ANDROID_SERIAL=<id> $0" >&2
    exit 1
  fi
  export ANDROID_SERIAL="${DEVICES[0]}"
fi
echo "Device: $ANDROID_SERIAL"

# --- Build ---
echo "Building $MODE APK …"
# Without a key.properties a release APK is only built when the debug
# key is allowed explicitly. That is fine for a device on the desk.
if [ "$MODE" = "release" ] && [ ! -f android/key.properties ] &&
  [ ! -f ../secrets/key.properties ]; then
  echo "No key.properties: signing with the debug key (local test only)."
  export ORG_GRADLE_PROJECT_allowDebugSigning=true
fi
flutter build apk "--$MODE"

APK="build/app/outputs/flutter-apk/app-$MODE.apk"
if [ ! -f "$APK" ]; then
  echo "ERROR: $APK not found." >&2
  exit 1
fi

# --- Transfer ---
echo "Installing $(basename "$APK") …"
adb install -r "$APK"

# --- Launch ---
if [ "$LAUNCH" -eq 1 ]; then
  # Plain sed, so it works with the GNU and the BSD tools.
  PKG="$(sed -n 's/^[[:space:]]*applicationId[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' \
    android/app/build.gradle.kts | head -1)"
  if [ -n "$PKG" ]; then
    echo "Launching $PKG …"
    adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 \
      >/dev/null 2>&1 || true
  fi
fi

echo "Done."
