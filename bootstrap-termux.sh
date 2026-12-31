#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

# One-command fresh setup. Existing checkouts are synced to GitHub's main branch.
REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
REPO_DIR="$HOME/canon-g1010-printing"

say() { printf '\n[CANON BOOTSTRAP] %s\n' "$*"; }
die() { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }

[ -n "${PREFIX:-}" ] && [ -d "$PREFIX" ] || die "Run this inside the Termux app on Android."
command -v pkg >/dev/null 2>&1 || die "Termux pkg command was not found."

say "Updating Termux..."
pkg update -y
pkg upgrade -y
pkg install -y git

if [ -d "$REPO_DIR/.git" ]; then
    say "Syncing existing checkout to GitHub (local tracked changes are replaced)..."
    git -C "$REPO_DIR" fetch --depth=1 origin main
    git -C "$REPO_DIR" reset --hard FETCH_HEAD
elif [ -e "$REPO_DIR" ]; then
    die "$REPO_DIR exists but is not a Git checkout. Rename it first, then rerun setup."
else
    say "Cloning project..."
    git clone --depth=1 "$REPO_URL" "$REPO_DIR"
fi

[ -f "$REPO_DIR/install-termux.sh" ] || die "install-termux.sh is missing from the repository."
say "Installing Canon G1010 dependencies and commands..."
exec bash "$REPO_DIR/install-termux.sh"
