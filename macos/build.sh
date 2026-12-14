#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
build_dir="${TMPDIR:-/tmp}/jermbubble-visualizer-build"
mkdir -p "$build_dir/module-cache"
for architecture in arm64 x86_64; do
 xcrun clang -O2 -target "${architecture}-apple-macosx12.0" -c "$project_dir/macos/MP3Decoder.c" -o "$build_dir/mp3-$architecture.o"
 xcrun swiftc -swift-version 5 -O -target "${architecture}-apple-macosx12.0" -module-cache-path "$build_dir/module-cache" -import-objc-header "$project_dir/macos/Bridging.h" "$project_dir/macos/AudioDecoder.swift" "$project_dir/macos/Audio.swift" "$project_dir/macos/Features.swift" "$project_dir/macos/Renderer.swift" "$project_dir/macos/Diagnostics.swift" "$project_dir/macos/App.swift" "$build_dir/mp3-$architecture.o" -o "$build_dir/JermBubbleVisualizer-$architecture"
done
stage="$(mktemp -d "$build_dir/package.XXXXXX")"
app="$stage/JermBubble Visualizer.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create "$build_dir/JermBubbleVisualizer-arm64" "$build_dir/JermBubbleVisualizer-x86_64" -output "$app/Contents/MacOS/JermBubbleVisualizer"
cp "$project_dir/macos/Info.plist" "$app/Contents/Info.plist"
cp "$project_dir/macos/Visualizer.metal" "$app/Contents/Resources/"
for asset in pc-room-v2 pc-head-v2 pc-body-v2 parol-sprites-v3 solar-plasma-v3 prism-glass-v3; do cp "$project_dir/assets/$asset.png" "$app/Contents/Resources/"; done
cp "$project_dir/examples/demo.wav" "$app/Contents/Resources/"
cp "$project_dir/vendor/minimp3/LICENSE" "$app/Contents/Resources/minimp3-LICENSE.txt"
xcrun swift -module-cache-path "$build_dir/module-cache" "$project_dir/macos/Icon.swift" "$build_dir/AppIcon.iconset"
cp "$build_dir/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [ -d "$project_dir/JermBubble Visualizer.app" ]; then mv "$project_dir/JermBubble Visualizer.app" "$build_dir/previous-app-$$.app"; fi
mv "$app" "$project_dir/"
rmdir "$stage"
printf 'Built: %s\n' "$project_dir/JermBubble Visualizer.app"
