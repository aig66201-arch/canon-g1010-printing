#!/data/data/com.termux/files/usr/bin/bash
set -e
BASE="/data/data/com.termux/files/home/canon-print"
[ -x "$BASE/print_safe.py" ] || [ -f "$BASE/print_safe.py" ] || { echo "print_safe.py is missing" >&2; exit 1; }
exec python3 "$BASE/print_safe.py" "$1" "$BASE/booklet-payload.bin" "1" "1" "1" "$BASE/progress.txt"
