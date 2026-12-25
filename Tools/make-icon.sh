#!/bin/zsh
# Renders the app icon with the app's own ink renderer.
set -e
cd "$(dirname "$0")/.."
mkdir -p Tools/out
swiftc -O -o Tools/out/make-icon \
  Typewriter/Model/PageFormat.swift Typewriter/Model/Manuscript.swift Typewriter/Model/TypeLayout.swift Typewriter/Model/Rand.swift \
  Typewriter/Render/InkRenderer.swift Typewriter/Render/PaperTexture.swift Tools/icon/main.swift 2>&1 | grep -E "error|warning" | head -20
Tools/out/make-icon Typewriter/Assets.xcassets/AppIcon.appiconset/icon-1024.png
