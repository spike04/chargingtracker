#!/usr/bin/env bash
#
# Builds the obfuscated release APK (64-bit ARM) and saves it, together with
# the symbols needed to read its crash traces, in release/<version>_<time>/.
#
#   ./scripts/build_release.sh                     build only
#   ./scripts/build_release.sh --install           build, then update the phone
#   ./scripts/build_release.sh --install <serial>  same, for one specific device
#
# To read an obfuscated crash trace later:
#   flutter symbolize -i trace.txt -d release/<build>/symbols/app.android-arm64.symbols

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

usage() {
  echo "Usage: $0 [--install [device-serial]]"
}

install=false
serial=""
case "${1:-}" in
  "") ;;
  --install) install=true; serial="${2:-}" ;;
  -h | --help) usage; exit 0 ;;
  *) usage >&2; exit 1 ;;
esac

# Settle on the device first, so a missing phone does not waste a build.
if $install; then
  adb="$(command -v adb || true)"
  adb="${adb:-${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb}"
  if [[ ! -x "$adb" ]]; then
    echo "adb was not found. Install the Android platform tools." >&2
    exit 1
  fi

  if [[ -z "$serial" ]]; then
    phones="$("$adb" devices | awk 'NR > 1 && $2 == "device" && $1 !~ /^emulator-/ { print $1 }')"
    if [[ -z "$phones" ]]; then
      echo "No phone found. Connect it and allow USB debugging." >&2
      exit 1
    fi
    if [[ "$(wc -l <<<"$phones")" -gt 1 ]]; then
      echo "More than one phone is connected. Pass one of these after --install:" >&2
      echo "$phones" >&2
      exit 1
    fi
    serial="$phones"
  elif [[ "$("$adb" -s "$serial" get-state 2>/dev/null || true)" != "device" ]]; then
    echo "Device $serial is not connected or not authorised." >&2
    exit 1
  fi
fi

if [[ ! -f android/key.properties ]]; then
  echo "Note: no android/key.properties, so this build uses the debug signing key."
fi

version="$(awk '/^version:/ { print $2; exit }' pubspec.yaml)"
out="release/${version}_$(date +%Y%m%d-%H%M%S)"
symbols="build/symbols/android"

flutter pub get
flutter analyze
flutter build apk --release \
  --target-platform android-arm64 \
  --obfuscate \
  --split-debug-info="$symbols"

mkdir -p "$out"
cp build/app/outputs/flutter-apk/app-release.apk "$out/chargingtracker-$version.apk"
cp -R "$symbols" "$out/symbols"

echo
echo "APK:     $out/chargingtracker-$version.apk"
echo "Symbols: $out/symbols"

if $install; then
  echo "Installing on $serial..."
  # -r updates in place and keeps the app's data. If the signing key differs
  # this fails: export a backup from the app before uninstalling anything.
  "$adb" -s "$serial" install -r "$out/chargingtracker-$version.apk"
fi
