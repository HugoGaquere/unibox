#!/usr/bin/env bash
# Creates Unibox.xcodeproj with a pinned XcodeGen. On GitHub's Macs, Homebrew can take minutes to install it, or fail.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.49.1
sha256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
dir=$(mktemp -d)
curl -fsSL --retry 3 --retry-all-errors -o "$dir/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
echo "$sha256  $dir/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$dir/xcodegen.zip" -d "$dir"
"$dir/xcodegen/bin/xcodegen" generate
