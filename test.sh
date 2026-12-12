#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build/ModuleCache
xcrun swiftc -target arm64-apple-macos27.0 -module-cache-path build/ModuleCache \
    Localization.swift Gestures.swift GestureBindings.swift Startup.swift Tests/InputChecks.swift Tests/LanguageChecks.swift Tests/Checks.swift -o build/Checks
build/Checks
