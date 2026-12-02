#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/editor-e2e
swiftc scripts/editor-e2e/*.swift -o .build/editor-e2e/driver
bundle=${1:-/Applications/MinaGrammar.app}
if [ "$#" -gt 0 ]; then shift; fi
if [ "${1:-}" = --selection-copy ] || [ "${1:-}" = --late-copy ] || [ "${1:-}" = --late-focus ] || [ "${1:-}" = --paste ] || [ "${1:-}" = --unregistered ] || [ "${1:-}" = --ignore-write ]; then
    host=$(mktemp -d)
    fixture="$host/Unregistered.app/Contents"
    mkdir -p "$fixture/MacOS"
    swiftc scripts/fixtures/UnregisteredEditor.swift -o "$fixture/MacOS/Editor"
    plutil -create xml1 "$fixture/Info.plist"
    plutil -insert CFBundleIdentifier -string org.example.MinaGrammarFixture "$fixture/Info.plist"
    plutil -insert CFBundleExecutable -string Editor "$fixture/Info.plist"
    plutil -insert CFBundlePackageType -string APPL "$fixture/Info.plist"
    "$fixture/MacOS/Editor" "$1" &
    editor_pid=$!
    trap 'kill "$editor_pid" 2>/dev/null || true; rm -rf "$host"' EXIT
    .build/editor-e2e/driver "$bundle" scripts/editor-e2e/fixture.html "$@"
    exit
fi
exec .build/editor-e2e/driver "$bundle" scripts/editor-e2e/fixture.html "$@"
