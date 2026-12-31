#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
REPO_DIR="$HOME/canon-g1010-printing"
APP_DIR="$HOME/canon-print"
BIN_DIR="$HOME/bin"
cyan='\033[1;36m'; green='\033[1;32m'; yellow='\033[1;33m'; reset='\033[0m'
info(){ printf "${cyan}%s${reset}\\n" "$*"; }
ok(){ printf "${green}%s${reset}\\n" "$*"; }
warn(){ printf "${yellow}%s${reset}\\n" "$*"; }
pause(){ printf '\\nPress Enter to return...'; read -r _ || true; }

install_update(){
  if [ -z "${PREFIX:-}" ] || ! command -v pkg >/dev/null 2>&1; then echo 'Run this inside Termux on Android.'; return 1; fi
  pkg update -y && pkg upgrade -y && pkg install -y git curl
  if [ -d "$REPO_DIR/.git" ]; then
    info 'Fetching the latest GitHub version...'
    git -C "$REPO_DIR" fetch origin main || return 1
    # Rebase local commits and temporarily stash uncommitted changes instead of failing on a fast-forward-only pull.
    if ! git -C "$REPO_DIR" pull --rebase --autostash origin main; then
      warn 'Update could not be completed automatically. Your local files were not hard-reset.'
      warn "Resolve the Git issue in: $REPO_DIR, then choose Install / Update again."
      return 1
    fi
  elif [ -e "$REPO_DIR" ]; then
    echo "$REPO_DIR exists but is not a Git repository. Rename it and retry."; return 1
  else
    git clone --depth=1 "$REPO_URL" "$REPO_DIR" || return 1
  fi
  bash "$REPO_DIR/install-termux.sh"
}

uninstall(){
  echo
  warn 'DELETE CANON G1010 PRINTING'
  echo '1) Remove Canon project, uploaded PDFs/jobs, Git checkout, and canon/print commands.'
  echo '2) Also remove the Debian container (deletes ALL data inside Debian).'
  echo '3) Cancel'
  read -rp 'Choose 1, 2 or 3: ' choice
  case "$choice" in 1|2) ;; *) echo 'Cancelled.'; return 0 ;; esac
  read -rp 'Type DELETE to confirm: ' confirm
  [ "$confirm" = 'DELETE' ] || { echo 'Cancelled.'; return 0; }
  [ -x "$APP_DIR/canon-web-stop" ] && "$APP_DIR/canon-web-stop" >/dev/null 2>&1 || true
  if [ "$choice" = '2' ] && command -v proot-distro >/dev/null 2>&1; then
    warn 'Removing Debian container...'
    proot-distro remove debian || warn 'Debian removal reported an error.'
  fi
  rm -rf "$APP_DIR" "$REPO_DIR" "$BIN_DIR/canon" "$BIN_DIR/print"
  for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    [ -f "$rc" ] || continue
    sed -i '/# >>> canon-g1010 commands >>>/,/# <<< canon-g1010 commands <<</d' "$rc" 2>/dev/null || true
  done
  ok 'Canon project and its canon/print commands have been removed.'
  warn 'Shared Termux packages were kept. Choice 1 also keeps the Debian container.'
  echo 'Close and reopen Termux to clear cached commands.'
  exit 0
}

while true; do
  clear 2>/dev/null || true
  printf "${cyan}========================================\\n  CANON G1010 SETUP MANAGER\\n========================================${reset}\\n"
  printf ' [1] / [I] Install\\n [2] / [U] Update\\n [3] / [D] Delete / Uninstall\\n [4] / [Q] Quit\\n\\n'
  read -rp 'Select a number or letter: ' choice || exit 0
  case "${choice,,}" in
    1|i|2|u) install_update; pause ;;
    3|d) uninstall ;;
    4|q) exit 0 ;;
    *) warn 'Invalid choice.'; pause ;;
  esac
done
