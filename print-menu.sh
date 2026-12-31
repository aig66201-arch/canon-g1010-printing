#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
REPO_DIR="$HOME/canon-g1010-printing"
APP_DIR="$HOME/canon-print"
BIN_DIR="$HOME/bin"
COMMAND_PATH="$BIN_DIR/print"
MARKER='# >>> canon-g1010-print command >>>'

cyan='\033[1;36m'; green='\033[1;32m'; yellow='\033[1;33m'; red='\033[1;31m'; reset='\033[0m'
info(){ printf "${cyan}%s${reset}\n" "$*"; }
ok(){ printf "${green}%s${reset}\n" "$*"; }
warn(){ printf "${yellow}%s${reset}\n" "$*"; }

pause(){ printf '\nPress Enter to return to menu...'; read -r _ || true; }

ensure_path(){
  mkdir -p "$BIN_DIR"
  local line='export PATH="$HOME/bin:$PATH"'
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    touch "$rc"
    if ! grep -Fq "$MARKER" "$rc"; then
      printf '\n%s\n%s\n%s\n' "$MARKER" "$line" '# <<< canon-g1010-print command <<<' >> "$rc"
    fi
  done
  case ":$PATH:" in *":$BIN_DIR:"*) ;; *) export PATH="$BIN_DIR:$PATH" ;; esac
}

install_or_update(){
  if ! command -v pkg >/dev/null 2>&1; then echo 'Run this inside Termux on Android.'; return 1; fi
  pkg update -y && pkg upgrade -y && pkg install -y git curl
  if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" pull --ff-only origin main
  elif [ -e "$REPO_DIR" ]; then
    echo "$REPO_DIR exists but is not a Git repository. Move it and retry."; return 1
  else
    git clone --depth=1 "$REPO_URL" "$REPO_DIR"
  fi
  bash "$REPO_DIR/install-termux.sh"
  ensure_path
  cp "$REPO_DIR/print-menu.sh" "$COMMAND_PATH"
  chmod +x "$COMMAND_PATH"
  ok 'Install/update finished. Type print to open this menu.'
}

start_server(){
  [ -x "$APP_DIR/canon-web-start" ] || { echo 'Project is not installed. Choose Install/update first.'; return 1; }
  "$APP_DIR/canon-web-start"
  printf '\nOpen in your Android browser: http://127.0.0.1:8765\n'
}
stop_server(){ [ -x "$APP_DIR/canon-web-stop" ] && "$APP_DIR/canon-web-stop" || echo 'Web server is not installed.'; }
show_status(){ [ -x "$APP_DIR/canon-web-status" ] && "$APP_DIR/canon-web-status" || echo 'Project is not installed.'; }

uninstall(){
  echo
  warn 'REMOVE CANON G1010 PRINTING'
  echo '1) Remove project files, uploaded PDFs/jobs, repository and the print command.'
  echo '2) Also remove the Debian container installed for this project (destructive: removes ALL data inside that Debian container).'
  echo '3) Cancel'
  read -rp 'Choose 1, 2 or 3: ' choice
  case "$choice" in
    1|2) ;;
    *) echo 'Cancelled.'; return 0 ;;
  esac
  read -rp 'Type DELETE to confirm: ' confirm
  [ "$confirm" = 'DELETE' ] || { echo 'Cancelled.'; return 0; }
  stop_server >/dev/null 2>&1 || true
  if [ "$choice" = '2' ] && command -v proot-distro >/dev/null 2>&1; then
    warn 'Removing the Debian container...'
    proot-distro remove debian || warn 'Debian removal reported an error; check proot-distro list.'
  fi
  rm -rf "$APP_DIR" "$REPO_DIR" "$COMMAND_PATH"
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    [ -f "$rc" ] || continue
    sed -i "/$(printf '%s' "$MARKER" | sed 's/[.[\*^$()+?{|]/\\&/g')/,+2d" "$rc" 2>/dev/null || true
  done
  ok 'Canon project files and print command removed.'
  warn 'Termux shared packages (for example Git, Python and proot-distro) were left installed because other apps/scripts may use them.'
  warn 'Option 2 also removes all data in the Debian container, not just printer packages.'
  echo 'Close and reopen Termux to clear the old command from the current shell.'
  exit 0
}

while true; do
  clear 2>/dev/null || true
  printf "${cyan}========================================\n  CANON G1010 PRINT MENU\n========================================${reset}\n"
  printf ' [1] / [I] Install or update\n'
  printf ' [2] / [S] Start web printing\n'
  printf ' [3] / [T] Stop web server\n'
  printf ' [4] / [C] Check server status\n'
  printf ' [5] / [U] Uninstall / delete\n'
  printf ' [6] / [Q] Quit\n\n'
  read -rp 'Select a number or letter: ' choice || exit 0
  case "${choice,,}" in
    1|i) install_or_update; pause ;;
    2|s) start_server; pause ;;
    3|t) stop_server; pause ;;
    4|c) show_status; pause ;;
    5|u) uninstall ;;
    6|q|q!) exit 0 ;;
    *) warn 'Invalid choice.'; pause ;;
  esac
done
