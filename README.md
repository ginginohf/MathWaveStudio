# MathWave Studio
A local macOS score editor. Each track evaluates a mathematical function into pitch. The same compiled expressions drive a phase-continuous synthesizer and Core Graphics plot. The native SwiftUI editor and CLI share their renderer.

Build with Apple Silicon Command Line Tools using `./scripts/build.sh`. Launch `dist/MathWave Studio.app`. Movie and compressed audio encoding use the local executable at `/opt/homebrew/bin/ffmpeg`. Integration tests use Python 3 and ffprobe. Run `python3 scripts/test.py` after building.

[Русское руководство](README_RU.md) · [Project format](AI_PROJECT_FORMAT.md) · [Audio engine](AUDIO.md)
