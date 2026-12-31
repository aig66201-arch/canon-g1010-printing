#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

# Fresh-install bootstrap for Canon G1010 Local Web Print.
# Run from the extracted/cloned project directory: bash install-termux.sh

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BASE="$HOME/canon-print"

say() { printf '\n\033[1;36m[CANON SETUP]\033[0m %s\n' "$*"; }
warn() { printf '\n\033[1;33m[WARNING]\033[0m %s\n' "$*" >&2; }
die() { printf '\n\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

[ -n "${PREFIX:-}" ] && [ -d "$PREFIX" ] || die "This installer must be run inside Termux on Android."

say "Updating Termux package lists and installed packages..."
pkg update -y
pkg upgrade -y

say "Installing Termux requirements..."
pkg install -y python proot-distro termux-api git
python -m pip install rich

say "Copying project files into $BASE (excluding Git metadata)..."
mkdir -p "$BASE"
# The repository's .git directory can contain large packed objects with
# restrictive permissions. It is not needed by the installed application.
# Copy each top-level project item except .git, preserving normal file modes.
find "$SCRIPT_DIR" -mindepth 1 -maxdepth 1 ! -name '.git' -exec cp -a -t "$BASE" -- {} +
mkdir -p "$BASE/jobs" "$BASE/documents"
cd "$BASE"
chmod +x ./*.sh ./canon-web-start ./canon-web-stop ./canon-web-status ./install-termux.sh 2>/dev/null || true

# Install separate commands: `canon` manages setup; `print` opens the printing UI.
mkdir -p "$HOME/bin"
cp "$BASE/canon-menu.sh" "$HOME/bin/canon"
cp "$BASE/print-command.sh" "$HOME/bin/print"
chmod +x "$HOME/bin/canon" "$HOME/bin/print"
for rc in "$HOME/.bashrc" "$HOME/.profile"; do
    touch "$rc"
    if ! grep -Fq '# >>> canon-g1010 commands >>>' "$rc"; then
        printf '\n%s\n%s\n%s\n' \
            '# >>> canon-g1010 commands >>>' \
            'export PATH="$HOME/bin:$PATH"' \
            '# <<< canon-g1010 commands <<<' >> "$rc"
    fi
done
export PATH="$HOME/bin:$PATH"

say "Checking the Debian container..."
# Do not rely on parsing `proot-distro list`: its display format can vary
# between proot-distro versions. A successful login proves the container exists
# and is usable. This also avoids the "container already exists" install error.
if proot-distro login debian -- true >/dev/null 2>&1; then
    say "Debian is already installed and accessible; reusing it."
else
    say "Debian is not accessible; attempting first-time installation..."
    if proot-distro install debian; then
        say "Debian installed."
    elif proot-distro login debian -- true >/dev/null 2>&1; then
        # Some versions can report an install error even though the named
        # container is present. Recheck and continue only if login works.
        say "Debian container exists and is accessible; continuing."
    else
        die "Could not install or access the Debian container. Check proot-distro output and run: proot-distro list"
    fi
fi

say "Installing Debian PDF and printing tools (this may take a while)..."
proot-distro login debian -- bash -lc '
    set -e
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y \
        python3 python3-pip python3-pypdf \
        ghostscript cups cups-filters printer-driver-gutenprint \
        usbutils
'

say "Checking for the Canon G1010 PPD expected by the print engine..."
if proot-distro login debian -- bash -lc \
    'test -s /root/Canon_G1010.ppd'; then
    say "Found /root/Canon_G1010.ppd."
else
    warn "The project archive does not include /root/Canon_G1010.ppd."
    warn "The Debian packages were installed, but a Canon G1010-compatible PPD/driver still needs to be installed and placed at:"
    warn "  Debian path: /root/Canon_G1010.ppd"
    warn "Do not rename an unrelated printer PPD to this filename."
fi

say "Checking Termux USB command..."
if ! command -v termux-usb >/dev/null 2>&1; then
    warn "termux-usb is not available yet. Install the Termux:API Android app from the same trusted source as Termux, then reopen Termux and run:"
    warn "  pkg install termux-api"
else
    say "termux-usb is available."
fi

cat <<'DONE'

============================================================
 SETUP COMMANDS
============================================================
Manage installation / updates / deletion:
  canon

Open the interactive web printing page:
  print

Start the local web print server directly:
  cd ~/canon-print
  ./canon-web-start

Open this on the SAME Android phone:
  http://127.0.0.1:8765

Check status:
  ./canon-web-status

Stop:
  ./canon-web-stop

IMPORTANT:
- Connect the Canon G1010 using a USB OTG adapter.
- Android may ask for USB permission when printing.
- Install the Termux:API Android app as well as the termux-api package.
- Printing requires a working Canon G1010-compatible PPD at
  /root/Canon_G1010.ppd inside the Debian container.
- Test with one copy first. USB transmission does not confirm that
  the printer physically completed every page.
============================================================
DONE
