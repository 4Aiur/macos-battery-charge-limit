#!/bin/bash
# Copyright 2026 Battery Limiter contributors
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")"

ROOT="$(cd ../.. && pwd)"
SRC="$ROOT/vendor/bclm_loop/Sources/bclm_loop"
TESTS="$ROOT/vendor/bclm_loop/Tests"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/bclm-verify.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "== logic assertions =="
swiftc main.swift "$SRC/SMC.swift" "$SRC/FirmwareLimit.swift" "$SRC/SleepPolicy.swift" -o "$TMP/verify"
"$TMP/verify"

echo
echo "== typecheck vendored XCTest =="
mkdir -p "$TMP/modules"
swiftc -emit-module -module-name XCTest -emit-module-path "$TMP/modules/XCTest.swiftmodule" XCTestShim.swift
cp "$TESTS/FirmwareLimitTests.swift" "$TMP/main.swift"
if ! swiftc -typecheck -I "$TMP/modules" \
    "$SRC/SMC.swift" "$SRC/FirmwareLimit.swift" "$SRC/SleepPolicy.swift" "$TMP/main.swift" 2> "$TMP/typecheck.log"; then
    cat "$TMP/typecheck.log"
    exit 1
fi
# The only expected noise on this machine is an IOKit deprecation warning.
grep -v "kIOMasterPortDefault\|DeprecatedDeclaration\|^ *[0-9]* |\|^ *|" "$TMP/typecheck.log" || true
echo "typecheck OK"
