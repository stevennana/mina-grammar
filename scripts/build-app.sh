#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
. ./scripts/bundle-name.sh
version=$(cat VERSION)
build_number=${BUILD_NUMBER:-1}
case "$build_number" in ""|*[!0-9]*) echo "Invalid build number" >&2; exit 1;; esac
printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || exit 1
swift build -c release --product LightGrammar
bin=$(swift build -c release --show-bin-path)
mkdir -p "$app/Contents/MacOS"
cp "$bin/LightGrammar" "$app/Contents/MacOS/LightGrammar"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.stevennana.LightGrammar</string>
  <key>CFBundleName</key><string>Light Grammar</string>
  <key>CFBundleExecutable</key><string>LightGrammar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build_number</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
plutil -replace CFBundleName -string "$display_name" "$app/Contents/Info.plist"
plutil -insert CFBundleDisplayName -string "$display_name" "$app/Contents/Info.plist"
if [ "${SIGN_IDENTITY:--}" = "-" ]; then
    codesign --force --sign - "$app"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
fi
codesign --verify --strict "$app"
printf '%s\n' "$app"
