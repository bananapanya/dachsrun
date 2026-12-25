#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${1:-$PWD/build}"
mkdir -p "$build"
build="$(cd "$build" && pwd)"
out="$build/DachsRun.app"
scratch="$(mktemp -d "$build/build.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
app="$scratch/DachsRun.app"
icons="$scratch/DachsRun.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
cp Info.plist "$app/Contents/Info.plist"
# The two languages of the app. Their folders are also what macOS chooses between.
cp -R Resources/ "$app/Contents/Resources/"
xcrun swift Scripts/MakeIcon.swift Assets/DachsRun.png "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/DachsRun.icns"
binaries=()
for arch in ${ARCHS:-$(uname -m)}; do
  case "$arch" in arm64|x86_64) ;; *) echo "Unsupported architecture: $arch" >&2; exit 1;; esac
  xcrun swiftc -parse-as-library -swift-version 5 -target "$arch-apple-macos14.0" -O -whole-module-optimization Sources/*.swift -o "$scratch/$arch"
  binaries+=("$scratch/$arch")
done
xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/DachsRun"
# macOS ties the login item to the signature. An ad-hoc one changes with every build,
# so use a real identity when there is one. SIGN_IDENTITY=- forces ad-hoc.
identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Developer ID Application: / && !found {print $2;found=1}')}"
if [[ -n "$identity" && "$identity" != "-" ]]; then
  stamp="--timestamp=none"
  [[ -n "${RELEASE:-}" ]] && stamp="--timestamp"
  # The hardened runtime sends no Apple event without the entitlement, and restarting is asked of macOS with one.
  codesign --force --options runtime --entitlements DachsRun.entitlements --sign "$identity" "$stamp" "$app"
else
  codesign --force --sign - --timestamp=none "$app"
fi
codesign --verify --strict "$app"
if [[ -e "$out" ]]; then
  if [[ "$(plutil -extract CFBundleIdentifier raw "$out/Contents/Info.plist")" != "com.bananapanya.dachsrun" ]]; then
    echo "Destination contains a different app" >&2; exit 1
  fi
  mv "$out" "$scratch/prior.app"
fi
mv "$app" "$out"
echo "$out"
