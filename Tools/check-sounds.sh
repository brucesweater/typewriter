#!/bin/zsh
# Synthesizes the sound bank on the Mac, writes WAVs to Tools/out/sounds and prints levels. Nothing is played.
set -e
cd "$(dirname "$0")/.."
mkdir -p Tools/out
swiftc -O -o Tools/out/check-sounds Typewriter/Audio/Synth.swift Typewriter/Model/Rand.swift Tools/sounds/main.swift 2>&1 | grep -E "error|warning" | head -20
Tools/out/check-sounds Tools/out/sounds
