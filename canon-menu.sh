#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
REPO_DIR="$HOME/canon-g1010-printing"
APP_DIR="$HOME/canon-print"
BIN_DIR="$HOME/bin"
BRANCH="main"

say() { printf '[CANON] %s\n' "$*"; }
die() { printf '[CANON ERROR] %s\n' "$*" >&2; exit 1; }
need_termux() { [ -n "${PREFIX:-}" ] && command -v pkg >/dev/null 2>&1 || die "Run this command inside Termux on Android."; }

install_project() {
    need_termux
    say "Updating Termux packages..."
    pkg update -y
    pkg upgrade -y
    pkg install -y git curl
    if [ -d "$REPO_DIR/.git" ]; then
        say "Syncing repository to GitHub main..."
        git -C "$REPO_DIR" fetch --depth=1 origin "$BRANCH"
        git -C "$REPO_DIR" reset --hard FETCH_HEAD
    elif [ -e "$REPO_DIR" ]; then
        die "$REPO_DIR exists but is not a Git checkout. Rename it and retry."
    else
        say "Cloning repository..."
        git clone --depth=1 --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
    fi
    bash "$REPO_DIR/install-termux.sh"
}

update_project() {
    need_termux
    [ -d "$REPO_DIR/.git" ] || {
        say "No Git checkout found; running install instead."
        install_project
        return
    }
    say "Fetching latest GitHub version..."
    git -C "$REPO_DIR" fetch --depth=1 origin "$BRANCH"
    # GitHub main is the source of truth. This avoids fast-forward/divergence failures.
    # Local tracked edits/commits in the checkout are intentionally replaced.
    git -C "$REPO_DIR" reset --hard FETCH_HEAD
    say "Applying updated project and dependencies..."
    bash "$REPO_DIR/install-termux.sh"
}

delete_project() {
    need_termux
    say "Stopping the Canon web server if running..."
    [ -x "$APP_DIR/canon-web-stop" ] && "$APP_DIR/canon-web-stop" >/dev/null 2>&1 || true
    rm -rf "$APP_DIR" "$REPO_DIR"
    rm -f "$BIN_DIR/canon" "$BIN_DIR/print"
    for rc in "$HOME/.bashrc" "$HOME/.profile"; do
        [ -f "$rc" ] || continue
        sed -i '/# >>> canon-g1010 commands >>>/,/# <<< canon-g1010 commands <<</d' "$rc" 2>/dev/null || true
    done
    say "Removed Canon project files, uploaded documents/jobs, Git checkout, and canon/print commands."
    say "Shared Termux packages and the Debian container were kept."
    say "To remove Debian too, run: canon delete-all"
}

delete_all() {
    delete_project
    if command -v proot-distro >/dev/null 2>&1; then
        say "Removing Debian container and ALL data inside it..."
        proot-distro remove debian
    else
        say "proot-distro is not installed; no Debian container was removed."
    fi
    say "Canon project and Debian container removal completed."
}

usage() {
    cat <<'HELP'
Canon G1010 setup manager (non-interactive)

Usage:
  canon install     Install or reinstall the project and dependencies
  canon update      Replace checkout with latest GitHub main and update install
  canon delete      Remove Canon files, documents/jobs, and canon/print commands
  canon delete-all  Same as delete, plus remove the entire Debian container
  canon help        Show this help

NOTE: update replaces local tracked Git changes in ~/canon-g1010-printing.
      delete-all permanently removes all data inside the Debian container.
      The print command remains the interactive printing interface.
HELP
}

case "${1:-help}" in
    install|i) install_project ;;
    update|u) update_project ;;
    delete|uninstall|d) delete_project ;;
    delete-all|purge) delete_all ;;
    help|-h|--help) usage ;;
    *) usage >&2; exit 2 ;;
esac
