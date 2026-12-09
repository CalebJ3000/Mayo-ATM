#!/bin/bash
# Waits for the ATM server, then opens the touchscreen full-screen.
until curl -sf http://localhost:5000/api/health >/dev/null; do sleep 1; done
BROWSER=$(command -v chromium-browser || command -v chromium)
exec "$BROWSER" --kiosk --noerrdialogs --disable-infobars --no-first-run \
  --disable-session-crashed-bubble --overscroll-history-navigation=0 \
  --check-for-update-interval=31536000 http://localhost:5000
