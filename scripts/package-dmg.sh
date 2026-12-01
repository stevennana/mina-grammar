#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
. ./scripts/bundle-name.sh
version=$(cat VERSION)
case "${1:-}" in
    --local) export SIGN_IDENTITY=- ;;
    "") : "${SIGN_IDENTITY:?Set the Developer ID Application signing identity}"
        : "${NOTARY_PROFILE:?Set the notarytool keychain profile}"
        [ "$SIGN_IDENTITY" != "-" ] || exit 1 ;;
    *) echo "Usage: $0 [--local]" >&2; exit 2 ;;
esac

./scripts/build-app.sh
output=.build/releases
mkdir -p "$output"
work=$(mktemp -d "$output/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/image"
ditto --norsrc --noextattr "$app" "$work/image/$bundle_stem.app"
codesign --verify --strict "$work/image/$bundle_stem.app"
ln -s /Applications "$work/image/Applications"
name="$bundle_stem-$version.dmg"
hdiutil create -fs HFS+ -format UDZO -volname "$display_name $version" -srcfolder "$work/image" "$work/$name"
if [ "${1:-}" != "--local" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$work/$name"
    xcrun notarytool submit "$work/$name" --keychain-profile "$NOTARY_PROFILE" --wait --output-format plist > "$work/notary.plist"
    [ "$(plutil -extract status raw "$work/notary.plist")" = Accepted ]
    xcrun stapler staple "$work/$name"
    xcrun stapler validate "$work/$name"
    spctl --assess --type open --context context:primary-signature "$work/$name"
fi
hdiutil verify "$work/$name"
mv "$work/$name" "$output/$name"
(cd "$output" && shasum -a 256 "./$name" > "$name.sha256")
