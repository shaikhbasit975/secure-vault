#!/usr/bin/env bash
# Builds the release APKs. If the build fails, prints the lines that explain
# why at the VERY END of the output (so the last lines of the log are useful)
# and copies them to the GitHub run summary.
# usage: bash tools/build_apk.sh [logfile]
log="${1:-build.log}"
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"

set +e
flutter build apk --release --split-per-abi \
  --target-platform android-arm64,android-arm \
  --obfuscate --split-debug-info=build/symbols 2>&1 | tee "$log"
code=${PIPESTATUS[0]}

if [ "$code" -ne 0 ]; then
  {
    echo
    echo "################ WHY THE BUILD FAILED (copy from here) ################"
    echo "--- Gradle failure block ---"
    awk '/^FAILURE:/{p=1} p{print} /^\* Try:/{if(p){exit}}' "$log" | head -60
    echo "--- Dart compile errors ---"
    grep -E "\.dart:[0-9]+:[0-9]+: (Error|error)|^Error: " "$log" | sort -u | head -60
    echo "--- Kotlin / resources / manifest / R8 / dependency errors ---"
    grep -E "^e: |error: |AAPT|Manifest merger failed|Missing class|R8:|Could not (find|resolve|get)|requires libraries and applications|OutOfMemory|Unresolved reference|Duplicate class" "$log" | sort -u | head -60
    echo "################ end of failure summary ################"
  } | tee -a "$summary"
fi
exit "$code"
