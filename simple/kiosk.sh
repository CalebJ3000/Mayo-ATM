#!/bin/bash
# Opens the ATM touchscreen full screen once the ATM program is running.
pgrep -f "chromium.*--kiosk" >/dev/null && exit 0     # already open
until curl -sf http://localhost:5000/health >/dev/null; do sleep 1; done
BROWSER=$(command -v chromium-browser || command -v chromium)
exec "$BROWSER" --kiosk --incognito --noerrdialogs --disable-infobars --no-first-run \
  --disable-session-crashed-bubble --overscroll-history-navigation=0 http://localhost:5000
