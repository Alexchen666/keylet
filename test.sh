#!/bin/bash
# Compiles the UI-free logic with tests/main.swift and runs it.
set -euo pipefail
cd "$(dirname "$0")"
OUT="$(mktemp -d)/tests"
swiftc -swift-version 5 Convert.swift Currency.swift Search.swift History.swift Layout.swift Hotkeys.swift Scroll.swift tests/main.swift -o "$OUT"
"$OUT"
