#!/bin/zsh
set -eu

source_dir=${0:A:h}
build_dir=${1:-"$source_dir/build"}
app="$build_dir/손짓.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build_dir/ModuleCache"
cp "$source_dir/Info.plist" "$app/Contents/Info.plist"
cp "$source_dir/Resources/SonjitIcon.icns" "$app/Contents/Resources/AppIcon.icns"
xcrun swiftc -O -target arm64-apple-macos27.0 -module-cache-path "$build_dir/ModuleCache" \
    "$source_dir/Localization.swift" "$source_dir/Gestures.swift" "$source_dir/Trackpad.swift" "$source_dir/CornerClicks.swift" \
    "$source_dir/GestureBindings.swift" "$source_dir/AppGestureEditor.swift" \
    "$source_dir/Startup.swift" "$source_dir/GestureArtwork.swift" "$source_dir/Dashboard.swift" "$source_dir/main.swift" \
    -o "$app/Contents/MacOS/Sonjit"
cp "$source_dir/LICENSE" "$app/Contents/Resources/LICENSE"
codesign --force --sign - "$app"
