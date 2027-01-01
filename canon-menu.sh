#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
APP="$HOME/canon-print"; BIN="$HOME/bin"
REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
TMP="$HOME/.canon-update-tmp"
say(){ printf '\n[CANON] %s\n' "$*"; }
die(){ printf '[CANON ERROR] %s\n' "$*" >&2; exit 1; }
need_termux(){ [ -n "${PREFIX:-}" ] && command -v pkg >/dev/null 2>&1 || die "Run inside Termux."; }
update_project(){
 need_termux
 command -v git >/dev/null 2>&1 || pkg install -y git
 say "Downloading latest GitHub main..."
 rm -rf "$TMP"
 git clone --depth=1 --branch main "$REPO_URL" "$TMP" || { rm -rf "$TMP"; die "Download failed. Check internet/repository access."; }
 bash "$TMP/install-termux.sh"
 rm -rf "$TMP"
 say "Canon update completed."
}
case "${1:-help}" in
 update|install) update_project ;;
 help|-h|--help)
 cat <<'EOF'
Canon installer commands:
  canon install   Install or refresh Canon G1010 printing
  canon update    Update to the latest GitHub main version
  print           Open the interactive print manager
EOF
 ;;
 *) die "Unknown command '$1'. Use: canon install | canon update" ;;
esac
