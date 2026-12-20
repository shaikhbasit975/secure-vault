#!/bin/sh
# Builds release APKs and writes APK_SIZE_REPORT.md. Run from the project root.
set -e
flutter build apk --release --split-per-abi --target-platform android-arm64,android-arm --obfuscate --split-debug-info=build/symbols

OUT=build/app/outputs/flutter-apk
REPORT=APK_SIZE_REPORT.md
{
  echo "# APK size report"
  echo
  echo "Generated: $(date -u +%Y-%m-%dT%H:%MZ)"
  echo "Flutter: $(flutter --version | head -1)"
  echo
  echo "| File | Size (bytes) | Size (MB) |"
  echo "|------|-------------:|----------:|"
  for f in "$OUT"/*.apk; do
    bytes=$(wc -c < "$f")
    mb=$(awk "BEGIN { printf \"%.2f\", $bytes/1048576 }")
    echo "| $(basename "$f") | $bytes | $mb |"
  done
} > "$REPORT"
cat "$REPORT"
