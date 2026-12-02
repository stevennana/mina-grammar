#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
. ./scripts/bundle-name.sh
version=$(cat VERSION)
build_number=${BUILD_NUMBER:-1}
case "$build_number" in ""|*[!0-9]*) echo "Invalid build number" >&2; exit 1;; esac
printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || exit 1
swift build -c release --product MinaGrammar
bin=$(swift build -c release --show-bin-path)
# Start with an empty bundle so upgrades of custom-named builds cannot ship an old executable.
work=$(mktemp -d .build/bundle.XXXXXX)
trap 'rm -rf "$work"' EXIT
stage="$work/$bundle_stem.app"
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources"
cp Resources/MinaGrammar.icns "$stage/Contents/Resources/"
cp Resources/SwiftCMark-LICENSE.txt "$stage/Contents/Resources/"
cp "$bin/MinaGrammar" "$stage/Contents/MacOS/MinaGrammar"
cat > "$stage/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.stevennana.LightGrammar</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Mina Grammar</string>
  <key>CFBundleIconFile</key><string>MinaGrammar.icns</string>
  <key>CFBundleExecutable</key><string>MinaGrammar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build_number</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
plutil -replace CFBundleName -string "$display_name" "$stage/Contents/Info.plist"
plutil -insert CFBundleDisplayName -string "$display_name" "$stage/Contents/Info.plist"
if [ "${SIGN_IDENTITY:--}" = "-" ]; then
    codesign --force --sign - "$stage"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$stage"
fi
codesign --verify --strict "$stage"
if [ -e "$app" ]; then mv "$app" "$work/previous"; fi
if ! mv "$stage" "$app"; then
    if [ -e "$work/previous" ]; then mv "$work/previous" "$app"; fi
    exit 1
fi
printf '%s\n' "$app"
