#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
TMP="$HOME/.canon-bootstrap-tmp"
[ -n "${PREFIX:-}" ] && command -v pkg >/dev/null 2>&1 || { echo "Run inside Termux."; exit 1; }
pkg update -y
pkg upgrade -y
pkg install -y git
rm -rf "$TMP"
git clone --depth=1 --branch main "$REPO_URL" "$TMP"
bash "$TMP/install-termux.sh"
rm -rf "$TMP"
echo "Only the installed application folder remains: ~/canon-print"
