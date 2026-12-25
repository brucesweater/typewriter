#!/bin/zsh
# Renders the demo letters on the Mac (page PNGs, close-ups, PDFs) into Tools/out.
set -e
cd "$(dirname "$0")/.."
mkdir -p Tools/out
swiftc -O -o Tools/out/render-sample \
  Typewriter/Model/PageFormat.swift Typewriter/Model/Manuscript.swift Typewriter/Model/TypeLayout.swift \
  Typewriter/Model/Rand.swift Typewriter/Model/Demo.swift \
  Typewriter/Render/InkRenderer.swift Typewriter/Render/PaperTexture.swift Typewriter/Render/PDFExporter.swift \
  Tools/sample/main.swift 2>&1 | grep -E "error|warning" | head -30
Tools/out/render-sample Tools/out
