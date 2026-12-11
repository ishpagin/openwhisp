#!/bin/bash
# Transcribe audio files with the app's GigaAM v3 engine code, outside the GUI.
# Downloads and installs the model into Application Support first if it's
# missing (the same path Settings uses), so the app finds it afterwards.
#
# Usage: ./scripts/gigaam-transcribe.sh <audio file>...

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SVC="$PROJECT_DIR/OpenWhisp/Services"
BUILD_DIR="$PROJECT_DIR/build/gigaam-harness"
mkdir -p "$BUILD_DIR"

swiftc -O -parse-as-library -target arm64-apple-macosx15.0 \
    -module-name GigaAMTranscribe \
    "$PROJECT_DIR/scripts/e2e/gigaam-harness.swift" \
    "$SVC/GigaAMFeatures.swift" \
    "$SVC/GigaAMDecoding.swift" \
    "$SVC/GigaAMRecognizer.swift" \
    "$SVC/GigaAMModel.swift" \
    "$SVC/WhisperModelPaths.swift" \
    "$SVC/ModelStorage.swift" \
    "$SVC/Instrumentation.swift" \
    "$PROJECT_DIR/OpenWhisp/Models/ModelDownloader.swift" \
    -o "$BUILD_DIR/gigaam-transcribe"

exec "$BUILD_DIR/gigaam-transcribe" "$@"
