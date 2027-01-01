# Canon G1010 Printing for Termux

## Commands

- `canon install` — install or refresh the application and Debian printing dependencies.
- `canon update` — download and apply the latest GitHub `main` branch.
- `print` — open the interactive menu.

## Interactive menu

The `print` command opens:

```text
CANON G1010 PRINT MANAGER
1. Web UI
2. Print
0. Exit
```

### Web UI submenu

The menu displays the current server status before the options:

```text
========== WEB UI ==========
Current status: RUNNING (PID ...) — http://127.0.0.1:8765
1. Start Web
2. Stop Web
3. Back
0. Exit
```

Start opens the local web interface. Stop stops the web server; active print child processes are not intentionally terminated. Option 3 returns to the main menu. Option 0 exits the complete interactive script.

### Print submenu

```text
========== PRINT ==========
1. Print Download/Canon folder
2. Print (enter PDF path)
3. Back
0. Exit
```

Option 1 lists PDF files found in Android Downloads (`~/storage/downloads`), `~/canon-print/Canon`, and `~/canon-print/documents`. Option 2 asks for a full PDF path. After choosing a PDF, the existing print workflow asks for printing mode, page range, quality, color mode, copies and confirmation.

## One application folder

Application files and persistent documents/jobs live in:

```text
~/canon-print/
```

`~/bin/canon` and `~/bin/print` are small command launchers, not additional application folders. There is no permanent Git checkout. The PDF picker folders are `~/storage/downloads`, `~/canon-print/Canon`, and `~/canon-print/documents`.

## Install

Install Termux and the Termux:API Android app from the same trusted distribution source. In Termux:

```bash
curl -fsSL https://raw.githubusercontent.com/aig66201-arch/canon-g1010-printing/main/bootstrap-termux.sh | bash
```

Reopen Termux or run `source ~/.bashrc`, then use `canon install` or `print`.

## Update

```bash
canon update
```

The updater downloads the latest `main` branch to a temporary staging directory, runs the installer, refreshes `~/canon-print`, and removes the staging directory. The installer retains `jobs`, `documents`, and `Canon` folders.

## Printing requirements

- Connect the Canon G1010 using a suitable USB OTG adapter and approve Android's USB permission prompt.
- Install the Termux:API Android app and Termux package (`pkg install termux-api`).
- A compatible Canon G1010 PPD must be installed at `/root/Canon_G1010.ppd` inside Debian. It is not bundled here.
- Debian, Ghostscript, CUPS, Gutenprint, Python and pypdf are installed by setup.
- Test with one copy first. USB transmission completion does not prove that the printer physically completed every page.

## Troubleshooting

- `canon` or `print` not found: run `source ~/.bashrc`, then `export PATH="$HOME/bin:$PATH"`.
- Web UI: choose `print` → `1` → `1`, or open `http://127.0.0.1:8765`.
- USB not detected: verify Termux:API app/package, reconnect OTG and approve permission.
- PPD warning: install a genuine compatible Canon G1010 PPD at `/root/Canon_G1010.ppd` inside Debian.
