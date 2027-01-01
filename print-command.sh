#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
APP="$HOME/canon-print"
[ -x "$APP/canon-web-start" ] || { echo "Canon is not installed. Run: canon update"; exit 1; }
"$APP/canon-web-start"
URL="http://127.0.0.1:8765"
echo "Opening Canon Web UI: $URL"
if command -v termux-open-url >/dev/null 2>&1; then termux-open-url "$URL" || echo "Open $URL manually."
else echo "Open $URL in your Android browser."
fi
