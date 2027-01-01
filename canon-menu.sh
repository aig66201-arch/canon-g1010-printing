#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
APP="$HOME/canon-print"
BIN="$HOME/bin"
REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
TMP="$HOME/.canon-update-tmp"
say(){ printf '\n[CANON] %s\n' "$*"; }
die(){ printf '[CANON ERROR] %s\n' "$*" >&2; exit 1; }
need_termux(){ [ -n "${PREFIX:-}" ] && command -v pkg >/dev/null 2>&1 || die "Run inside Termux."; }

install_from(){
  local source="$1"
  bash "$source/install-termux.sh"
}
update_project(){
  need_termux
  command -v git >/dev/null 2>&1 || pkg install -y git
  say "Downloading the latest Canon project..."
  rm -rf "$TMP"
  git clone --depth=1 --branch main "$REPO_URL" "$TMP" || { rm -rf "$TMP"; die "Update download failed. Check internet and repository access."; }
  say "Applying update to the single installation folder..."
  bash "$TMP/install-termux.sh"
  rm -rf "$TMP"
  say "Update finished."
}
delete_project(){
  need_termux
  [ -x "$APP/canon-web-stop" ] && "$APP/canon-web-stop" >/dev/null 2>&1 || true
  rm -rf "$APP"
  rm -f "$BIN/canon" "$BIN/print"
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    [ -f "$rc" ] || continue
    sed -i '/# >>> canon-g1010 commands >>>/,/# <<< canon-g1010 commands <<</d' "$rc" || true
  done
  say "Canon application and its documents/jobs removed. Debian and shared packages kept."
}
delete_all(){ delete_project; command -v proot-distro >/dev/null 2>&1 && proot-distro remove debian || true; }
web_ui(){
  [ -x "$APP/canon-web-start" ] || die "Not installed. Run: canon update"
  "$APP/canon-web-start"
  if command -v termux-open-url >/dev/null 2>&1; then termux-open-url http://127.0.0.1:8765 || true
  else say "Open http://127.0.0.1:8765 in your Android browser."
  fi
}
print_cli(){
  [ -x "$APP/booklet_print.sh" ] || die "Not installed. Run: canon update"
  printf 'PDF file path (example: /sdcard/Download/file.pdf): '
  IFS= read -r pdf
  [ -n "$pdf" ] || { say "No file selected."; return; }
  [ -f "$pdf" ] || die "File not found: $pdf"
  "$APP/booklet_print.sh" "$pdf"
}
usage(){ cat <<'EOF'
Usage: canon [update|install|delete|delete-all|help]
  canon        Open the main menu
  canon update Download and apply the latest GitHub main version
  canon install Install/update from the latest GitHub main version
  canon delete Remove Canon files (keeps Debian)
  canon delete-all Also remove the Debian container and all its data
EOF
}
case "${1:-menu}" in
 update|install|u|i) update_project; exit 0;;
 delete|uninstall|d) delete_project; exit 0;;
 delete-all|purge) delete_all; exit 0;;
 help|-h|--help) usage; exit 0;;
 menu) ;;
 *) usage >&2; exit 2;;
esac
need_termux
while true; do
  printf '\n====================================\n'
  printf '       CANON G1010 PRINT MANAGER\n'
  printf '====================================\n'
  printf '1. Web UI\n2. Print\n3. Exit\n'
  printf 'Choose an option: '
  IFS= read -r choice || exit 0
  case "$choice" in
    1) web_ui ;;
    2) print_cli ;;
    3) say "Goodbye."; exit 0 ;;
    *) say "Invalid option. Please enter 1, 2, or 3." ;;
  esac
done
