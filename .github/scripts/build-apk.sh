#!/usr/bin/env bash
set -euo pipefail

log=$(mktemp)
trap 'rm -f "$log"' EXIT

# Only retry transient download errors. The final attempt has no delay.
transient='(status code|response code:|HTTP/[0-9.]+) (408|429|5[0-9]{2})|Too Many Requests|Connection reset|Connection timed out|Read timed out|Temporary failure in name resolution'
for delay in 30 60 120 0; do
  if flutter build apk --release "$@" 2>&1 | tee "$log"; then
    exit 0
  else
    status=$?
  fi

  if (( delay == 0 )) || ! grep -Eiq "$transient" "$log"; then
    exit "$status"
  fi
  echo "::warning::APK build hit a network error. Retrying in ${delay}s."
  sleep "$delay"
done
