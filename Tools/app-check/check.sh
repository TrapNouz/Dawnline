#!/bin/sh
# Checks the types of the whole app on Linux, against hand-written stand-ins for Apple's frameworks. Takes seconds, prints nothing when all is well.
# The stand-ins only hold what the app uses. "No member" can also mean that something is missing there: add it to SwiftUI.swift.
cd "$(dirname "$0")/../.." || exit 1
here=Tools/app-check out=.build/app-check
mkdir -p $out
swift build 2>&1 | grep "error:" && exit 1
if [ ! -f $out/SwiftUI.swiftmodule ] || [ $here/SwiftUI.swift -nt $out/SwiftUI.swiftmodule ]; then
  swiftc -swift-version 5 -parse-as-library -emit-module -module-name SwiftUI -emit-module-path $out/SwiftUI.swiftmodule $here/SwiftUI.swift 2>&1 | grep "error" && exit 1
fi
core=$(find .build -name DawnlineCore.swiftmodule -path "*debug*" | head -1)
python3 $here/prepare.py App $out/app
# In batches: file by file it takes ten times as long.
errors=$(swiftc -typecheck -enable-batch-mode -j4 -swift-version 6 -strict-concurrency=complete -module-name Dawnline -I $out -I "$(dirname "$core")" $here/Whole.swift $out/app/*.swift 2>&1 | grep -E "(error|warning):" | grep "^[/A-Za-z.]" | sort -u)
[ -z "$errors" ] || { echo "$errors"; exit 1; }
