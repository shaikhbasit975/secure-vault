#!/usr/bin/env bash
# Builds the release APKs.
#  * Retries (up to 3 times) when the failure is a network problem while
#    downloading Gradle/Maven files, which happens now and then on CI.
#  * If the build still fails, prints the lines that explain why at the VERY
#    END of the output and copies them to the GitHub run summary.
# usage: bash tools/build_apk.sh [logfile]
log="${1:-build.log}"
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"
max_attempts=3
network_pattern="Could not (get resource|download|GET|HEAD)|Could not resolve [a-z]|Connection (reset|refused|timed out)|Read timed out|Remote host terminated|Premature end of Content-Length|Received status code (5[0-9][0-9]|429)|Network is unreachable|Unknown host|UnknownHostException|SSLHandshakeException|SocketTimeoutException|Software caused connection abort"

set +e
attempt=1
while true; do
  flutter build apk --release --split-per-abi \
    --target-platform android-arm64,android-arm \
    --obfuscate --split-debug-info=build/symbols 2>&1 | tee "$log"
  code=${PIPESTATUS[0]}
  [ "$code" -eq 0 ] && break
  if [ "$attempt" -lt "$max_attempts" ] && grep -qE "$network_pattern" "$log"; then
    echo "::warning::Network problem while downloading build dependencies. Retrying (attempt $((attempt + 1)) of $max_attempts) in 30 seconds."
    attempt=$((attempt + 1))
    sleep 30
    continue
  fi
  break
done

if [ "$code" -ne 0 ]; then
  {
    echo
    echo "################ WHY THE BUILD FAILED (copy from here) ################"
    echo "attempts: $attempt of $max_attempts"
    echo "--- Gradle failure block ---"
    awk '/^FAILURE:/{p=1} p{print} /^\* Try:/{if(p){exit}}' "$log" | head -60
    echo "--- Dart compile errors ---"
    grep -E "\.dart:[0-9]+:[0-9]+: (Error|error)|^Error: " "$log" | sort -u | head -60
    echo "--- Kotlin / resources / manifest / R8 / dependency errors ---"
    grep -E "^e: |error: |AAPT|Manifest merger failed|Missing class|R8:|Could not (find|resolve|get)|requires libraries and applications|OutOfMemory|Unresolved reference|Duplicate class" "$log" | sort -u | head -60
    if grep -qE "$network_pattern" "$log"; then
      echo "--- Diagnosis ---"
      echo "This looks like a network problem on the GitHub runner while downloading dependencies, not a code error. Re-run the workflow (Actions > the run > Re-run all jobs)."
    fi
    echo "################ end of failure summary ################"
  } | tee -a "$summary"
fi
exit "$code"
