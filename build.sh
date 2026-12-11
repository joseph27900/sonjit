#!/bin/zsh
set -eu

source_dir=${0:A:h}
build_dir=${1:-"$source_dir/build"}
app="$build_dir/손짓.app"
iconset="$build_dir/AppIcon.iconset"
icon_source="$source_dir/Resources/SonjitIcon.png"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build_dir/ModuleCache" "$iconset"
cp "$source_dir/Info.plist" "$app/Contents/Info.plist"
for size in 16 32 128 256 512; do
    double_size=$((size * 2))
    sips -z "$size" "$size" "$icon_source" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$double_size" "$double_size" "$icon_source" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
xcrun swiftc -O -target arm64-apple-macos27.0 -module-cache-path "$build_dir/ModuleCache" \
    "$source_dir/Gestures.swift" "$source_dir/Trackpad.swift" "$source_dir/CornerClicks.swift" \
    "$source_dir/GestureBindings.swift" "$source_dir/AppGestureEditor.swift" \
    "$source_dir/Dashboard.swift" "$source_dir/main.swift" \
    -o "$app/Contents/MacOS/Sonjit"
codesign --force --sign - "$app"
