#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
export CLANG_MODULE_CACHE_PATH="$(pwd)/.build/module-cache"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]; then
    sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
swiftc -parse-as-library -sdk "$sdk" Sources/CaffeinateMenuBar/ActivityState.swift Tests/ActivityStateTests.swift -o .build/activity-tests
.build/activity-tests
