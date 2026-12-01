# Sourced by the app and DMG builders, from the repository root.
display_name=${APP_NAME-Light Grammar}
bundle_stem=${APP_NAME-LightGrammar}
case "$bundle_stem" in
    ""|*/*|*:*|*'
'*) echo "APP_NAME must be a nonempty file name without slash, colon or control characters." >&2; exit 2 ;;
esac
if printf '%s' "$bundle_stem" | LC_ALL=C grep -q '[[:cntrl:]]' ||
   ! printf '%s' "$bundle_stem" | grep -q '[^[:space:]]'; then
    echo "APP_NAME must contain visible text without control characters." >&2
    exit 2
fi
app=".build/$bundle_stem.app"
