#!/usr/bin/env bash
# Verify actual Android output, never only the export preset.
set -euo pipefail
cd "$(dirname "$0")/.."
apk="${1:?pass APK path}"
report="${2:?pass report path}"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
test -n "$sdk"
test -s "$apk"
aapt="$(find "$sdk/build-tools" -type f -name aapt | sort -V | tail -1)"
signer="$(find "$sdk/build-tools" -type f -name apksigner | sort -V | tail -1)"
test -x "$aapt"
test -x "$signer"
version="$(sed -n 's/^version\/name="\(.*\)"$/\1/p' export_presets.cfg)"
code="$(sed -n 's/^version\/code=\([0-9]*\)$/\1/p' export_presets.cfg)"
test -n "$version"
test -n "$code"
grep -Fxq "config/version=\"$version\"" project.godot
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
unzip -tq "$apk"
unzip -Z1 "$apk" > "$scratch/entries"
abis="$(awk -F/ '/^lib\/[^/]+\/.*\.so$/ { print $2 }' "$scratch/entries" | sort -u)"
test "$abis" = arm64-v8a
"$aapt" dump badging "$apk" > "$scratch/badging"
"$aapt" dump permissions "$apk" > "$scratch/permissions"
"$aapt" dump xmltree "$apk" AndroidManifest.xml > "$scratch/manifest"
grep -Fq "package: name='com.projectzero.crownofash' versionCode='$code' versionName='$version'" "$scratch/badging"
grep -q '^launchable-activity:' "$scratch/badging"
if grep -Fq 'android.permission.INTERNET' "$scratch/permissions" || grep -Fq 'android.permission.INTERNET' "$scratch/manifest"; then
  echo "APK unexpectedly requests network access" >&2
  exit 1
fi
"$signer" verify --verbose --print-certs "$apk" > "$scratch/signature"
{
  printf 'PROJECT ZERO: Crown of Ash — APK validation\n'
  printf 'Commit: %s\n' "${GITHUB_SHA:-$(git rev-parse HEAD)}"
  printf 'Version: %s (%s)\n' "$version" "$code"
  printf 'ABI: %s\nINTERNET permission: absent\n' "$abis"
  printf '\nAPK SHA256:\n'
  sha256sum "$apk"
  printf '\nAndroid package details:\n'
  grep -E '^package:|^sdkVersion:|^targetSdkVersion:|^launchable-activity:|^native-code:' "$scratch/badging"
  printf '\nManifest orientation:\n'
  grep 'screenOrientation' "$scratch/manifest" || true
  printf '\nPermissions:\n'
  cat "$scratch/permissions"
  printf '\nSignature verification:\n'
  cat "$scratch/signature"
} | tee "$report"
