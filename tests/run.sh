#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/jermbubble-tests.XXXXXX")"
python3 "$project_dir/tests/check_scope.py"
python3 "$project_dir/tests/fixtures.py" "$test_dir/fixtures"
architecture="$(uname -m)"
cache_dir="${TMPDIR:-/tmp}/jermbubble-visualizer-build/module-cache"
xcrun clang -O2 -target "${architecture}-apple-macosx12.0" -c "$project_dir/macos/MP3Decoder.c" -o "$test_dir/mp3.o"
xcrun swiftc -swift-version 5 -O -target "${architecture}-apple-macosx12.0" -module-cache-path "$cache_dir" -import-objc-header "$project_dir/macos/Bridging.h" "$project_dir/macos/AudioDecoder.swift" "$project_dir/macos/Audio.swift" "$project_dir/macos/Features.swift" "$project_dir/tests/CoreTests.swift" "$test_dir/mp3.o" -o "$test_dir/core-tests"
"$test_dir/core-tests" "$test_dir/fixtures"
python3 "$project_dir/tests/integration.py"
printf 'GPU validation fixtures: %s\n' "$test_dir/fixtures"
