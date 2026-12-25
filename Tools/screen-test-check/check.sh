#!/bin/sh
# Finds mistakes on Linux, in seconds, before a Mac spends a long time on them. Prints nothing when all is well.
cd "$(dirname "$0")/../.." || exit 1
# Two types with one name. The app only compiles on a Mac, so nothing else here would notice.
twice=$(grep -hoE '^(@[A-Za-z]+(\([^)]*\))? )*(private |fileprivate )?(final )?(struct|class|enum|actor|protocol) [A-Za-z0-9_]+' App/*.swift | awk '{print $NF}' | sort | uniq -d)
[ -z "$twice" ] || { echo "More than one type is called:" $twice; exit 1; }
# The types of the screen tests.
tests=.build/screen-tests.swift
mkdir -p .build
# Apple's way to run actions only exists on a Mac. Its names are in XCUI.swift too.
sed 's/^import AppIntentsTesting$//' "${1:-Tests/UITests/DawnlineUITests.swift}" > $tests
errors=$(swiftc -typecheck -swift-version 5 -module-name UITests Tools/screen-test-check/XCUI.swift $tests 2>&1 | grep "error:" | sort -u)
[ -z "$errors" ] || { echo "$errors"; exit 1; }
