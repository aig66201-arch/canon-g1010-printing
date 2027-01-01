#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BASE="$HOME/canon-print"
say(){ printf '\n[CANON SETUP] %s\n' "$*"; }
warn(){ printf '\n[WARNING] %s\n' "$*" >&2; }
die(){ printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }
[ -n "${PREFIX:-}" ] && [ -d "$PREFIX" ] || die "Run this installer inside Termux."
say "Updating Termux packages..."
pkg update -y
pkg upgrade -y
pkg install -y python proot-distro termux-api git curl
python -m pip install --upgrade rich
say "Installing project into the single folder: $BASE"
mkdir -p "$BASE"
find "$SCRIPT_DIR" -mindepth 1 -maxdepth 1 ! -name '.git' ! -name 'jobs' ! -name 'documents' -exec cp -a -t "$BASE" -- {} +
mkdir -p "$BASE/jobs" "$BASE/documents" "$BASE/Canon"
chmod +x "$BASE"/*.sh "$BASE"/canon-web-* 2>/dev/null || true
mkdir -p "$HOME/bin"
cp "$BASE/canon-menu.sh" "$HOME/bin/canon"
cp "$BASE/print-command.sh" "$HOME/bin/print"
chmod +x "$HOME/bin/canon" "$HOME/bin/print" "$BASE/print-menu.sh"
for rc in "$HOME/.bashrc" "$HOME/.profile"; do
  touch "$rc"
  if ! grep -Fq '# >>> canon-g1010 commands >>>' "$rc"; then
    printf '\n%s\n%s\n%s\n' '# >>> canon-g1010 commands >>>' 'export PATH="$HOME/bin:$PATH"' '# <<< canon-g1010 commands <<<' >> "$rc"
  fi
done
export PATH="$HOME/bin:$PATH"
say "Checking Debian container..."
if ! proot-distro login debian -- true >/dev/null 2>&1; then
  proot-distro install debian || proot-distro login debian -- true >/dev/null 2>&1 || die "Cannot install/access Debian."
fi
say "Installing Debian printing dependencies..."
proot-distro login debian -- bash -lc '
 set -e
 export DEBIAN_FRONTEND=noninteractive
 apt-get update
 apt-get install -y python3 python3-pip python3-pypdf ghostscript cups cups-filters printer-driver-gutenprint usbutils
 python3 -c "from pypdf import PdfReader, PdfWriter, Transformation" || { echo "PDF processing dependency installation failed." >&2; exit 1; }
'
if proot-distro login debian -- bash -lc 'test -s /root/Canon_G1010.ppd'; then
  say "Canon G1010 PPD found."
else
  warn "Canon G1010 PPD is not bundled. Printing requires a compatible PPD at /root/Canon_G1010.ppd inside Debian."
fi
command -v termux-usb >/dev/null 2>&1 || warn "Install the Termux:API Android app and run: pkg install termux-api"
say "Installation complete. Run 'canon' for the menu or 'canon update' to update."
