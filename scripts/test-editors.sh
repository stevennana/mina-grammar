#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/editor-e2e
swiftc scripts/editor-e2e/Harness.swift scripts/editor-e2e/main.swift -o .build/editor-e2e/driver
bundle=${1:-/Applications/LightGrammar.app}
if [ "$#" -gt 0 ]; then shift; fi
exec .build/editor-e2e/driver "$bundle" scripts/editor-e2e/fixture.html "$@"
