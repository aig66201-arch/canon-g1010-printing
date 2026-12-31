#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

# One-command bootstrap for a completely fresh Termux installation.
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/aig66201-arch/canon-g1010-printing/main/bootstrap-termux.sh | bash

REPO_URL="https://github.com/aig66201-arch/canon-g1010-printing.git"
REPO_DIR="$HOME/canon-g1010-printing"

say() { printf '\n\033[1;36m[CANON BOOTSTRAP]\033[0m %s\n' "$*"; }
die() { printf '\n\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

[ -n "${PREFIX:-}" ] && [ -d "$PREFIX" ] || die "Run this script inside the Termux app on Android."
command -v pkg >/dev/null 2>&1 || die "Termux pkg command was not found. Install the official Termux app first."

say "Updating fresh Termux package lists..."
pkg update -y
say "Upgrading installed Termux packages..."
pkg upgrade -y
say "Installing Git and download support..."
pkg install -y git

if [ -d "$REPO_DIR/.git" ]; then
  say "Existing repository found. Updating it from GitHub..."
  git -C "$REPO_DIR" fetch --depth=1 origin main
  git -C "$REPO_DIR" pull --ff-only origin main
else
  if [ -e "$REPO_DIR" ]; then
    die "$REPO_DIR already exists but is not a Git repository. Rename or remove it, then run this command again."
  fi
  say "Downloading Canon G1010 Printing from GitHub..."
  git clone --depth=1 "$REPO_URL" "$REPO_DIR"
fi

[ -f "$REPO_DIR/install-termux.sh" ] || die "install-termux.sh was not found in the downloaded repository."
say "Starting the full Termux and Debian dependency installer..."
exec bash "$REPO_DIR/install-termux.sh"
