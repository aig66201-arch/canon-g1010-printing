#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
APP_DIR="$HOME/canon-print"
[ -x "$APP_DIR/canon-web-start" ] || {
  echo 'Canon printing is not installed yet.'
  echo 'Run: canon  (then choose Install)'
  exit 1
}
"$APP_DIR/canon-web-start"
URL='http://127.0.0.1:8765'
printf '\\nOpening the interactive Canon printing page: %s\\n' "$URL"
if command -v termux-open-url >/dev/null 2>&1; then
  termux-open-url "$URL" >/dev/null 2>&1 || echo "If the browser did not open, visit $URL manually."
else
  echo "Open this address in your Android browser: $URL"
fi
