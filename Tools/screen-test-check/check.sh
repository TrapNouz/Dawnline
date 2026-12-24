#!/bin/sh
# Checks the types of the screen tests on Linux, in seconds, before a Mac spends an hour on them. Prints nothing when all is well.
cd "$(dirname "$0")/../.." || exit 1
errors=$(swiftc -typecheck -swift-version 5 -module-name UITests Tools/screen-test-check/XCUI.swift "${1:-Tests/UITests/DawnlineUITests.swift}" 2>&1 | grep "error:" | sort -u)
[ -z "$errors" ] || { echo "$errors"; exit 1; }
