#!/bin/bash
# Starts the Camaro UI full screen with no mouse pointer, and restarts it if it crashes.
# Leaving on purpose (Settings > Exit to desktop, or Alt+F4) exits with code 0 and stays closed.
# Log: ~/.cache/camaro-hmi.log

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$HERE/../build/linux/arm64/release/bundle/camaro_hmi"
LOG="$HOME/.cache/camaro-hmi.log"

export NO_AT_BRIDGE=1 CAMARO_FULLSCREEN=1 CAMARO_HIDE_CURSOR=1

mkdir -p "$(dirname "$LOG")"
# Keep the log small: start fresh once it passes 1 MB.
[ -f "$LOG" ] && [ "$(stat -c %s "$LOG")" -gt 1048576 ] && mv "$LOG" "$LOG.old"

fails=0
while true; do
  if [ ! -x "$APP" ]; then
    echo "$(date '+%F %T') not built yet: $APP (run: flutter build linux --release)" >>"$LOG"
    exit 1
  fi
  echo "$(date '+%F %T') starting" >>"$LOG"
  start=$(date +%s)
  "$APP" >>"$LOG" 2>&1
  code=$?
  if [ "$code" -eq 0 ]; then
    echo "$(date '+%F %T') closed on purpose" >>"$LOG"
    exit 0
  fi
  echo "$(date '+%F %T') stopped with code $code, restarting" >>"$LOG"
  # Give up after 5 crashes in a row within 10 s of starting, so a broken build can't loop forever.
  if [ $(( $(date +%s) - start )) -lt 10 ]; then fails=$((fails + 1)); else fails=0; fi
  if [ "$fails" -ge 5 ]; then
    echo "$(date '+%F %T') keeps crashing at start-up, giving up" >>"$LOG"
    exit 1
  fi
  sleep 2
done
