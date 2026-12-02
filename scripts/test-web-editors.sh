#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
bundle=${1:-/Applications/MinaGrammar.app}
browser=${2:-chrome}
case "$browser" in chrome|safari) ;; *) exit 2 ;; esac
work=.build/web-editors
mkdir -p "$work"
for file in fixture.html fixture.js package.json package-lock.json models.js; do
    cp "scripts/web-editors/$file" "$work/"
done
(cd "$work" && npm ci --ignore-scripts --no-audit --no-fund >&2 && node_modules/.bin/esbuild models.js --bundle --outfile=models.bundle.js >&2)
portfile=$(mktemp)
python3 scripts/web-editors/serve.py "$work" "$portfile" >/dev/null 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; rm -f "$portfile"' EXIT
while [ ! -s "$portfile" ]; do kill -0 "$server"; sleep 0.05; done
MG_MATRIX_PORT=$(cat "$portfile") scripts/test-editors.sh "$bundle" "--web-$browser"
