# Canon G1010 Printing for Termux — Complete Guide

A local web printing interface plus a separate Termux setup manager for the Canon G1010 printing scripts. This guide covers first-time setup, daily use, updates, troubleshooting, and complete removal.

> **Important:** This project is intended to run on Android inside Termux. A Canon G1010-compatible PPD/driver is still required inside Debian at `/root/Canon_G1010.ppd`; it is not bundled in this repository. Actual USB printing also requires the Termux:API Android app, the `termux-api` package, a suitable USB OTG connection, and Android USB permission.

## Contents

1. [What the project does](#what-the-project-does)
2. [First-time setup — easiest method](#first-time-setup--easiest-method)
3. [First-time setup — manual method](#first-time-setup--manual-method)
4. [Use the `canon` setup manager and `print` command](#use-the-canon-setup-manager-and-print-command)
5. [Start, stop, and open the web printer](#start-stop-and-open-the-web-printer)
6. [Printing modes](#printing-modes)
7. [Update the project](#update-the-project)
8. [Uninstall and delete everything](#uninstall-and-delete-everything)
9. [Troubleshooting](#troubleshooting)
10. [Files and limitations](#files-and-limitations)

## What the project does

The local browser interface communicates with the Python server on the same Android phone:

`Android browser → 127.0.0.1:8765 → server.py → existing print scripts → Debian printing tools → USB → Canon G1010`

The web server binds to `127.0.0.1` only. It is designed for access from the same phone, not from other devices on Wi-Fi.

## First-time setup — easiest method

Use this method on a fresh Termux installation. Install the **Termux** Android app and the **Termux:API** Android app from the same trusted source first (for example, F-Droid or the official Termux GitHub releases). Do not mix apps from sources with different signing keys.

1. Open Termux.
2. Make sure the phone has an internet connection.
3. Paste and run this command:

```bash
curl -fsSL https://raw.githubusercontent.com/aig66201-arch/canon-g1010-printing/main/bootstrap-termux.sh | bash
```

The bootstrap script updates Termux, installs Git, downloads the repository, and runs `install-termux.sh`. The installer installs Termux dependencies, sets up Debian with the required printing packages, copies the project into `~/canon-print`, and installs two commands in `~/bin`: `canon` for install/update/delete and `print` for the interactive printing page.

If the command says `curl: command not found`, use the manual method below. If the command fails because the repository folder already exists, see [Troubleshooting](#troubleshooting).

When setup finishes, close and reopen Termux. You can also run `source ~/.bashrc` in the current shell. Then type:

```bash
print
```

## First-time setup — manual method

Use this if you prefer to clone the repository yourself or the one-command bootstrap is unavailable.

```bash
pkg update -y
pkg upgrade -y
pkg install -y git curl

git clone https://github.com/aig66201-arch/canon-g1010-printing.git
cd canon-g1010-printing
bash install-termux.sh
```

The installer will:

- update and upgrade Termux packages;
- install Python, `proot-distro`, Git, and Termux API command support;
- install the Python `rich` package used by the progress display;
- copy the project to `~/canon-print` and create the document/job folders;
- install the `canon` setup manager and `print` launcher in `~/bin`, and add `~/bin` to the shell PATH;
- install a Debian container if one is not already installed;
- update Debian and install Python, pypdf, Ghostscript, CUPS, Gutenprint, and USB utilities;
- check whether `/root/Canon_G1010.ppd` exists inside Debian.

The first setup can take several minutes. Keep the phone online and allow package installation to finish. Android may show a USB permission prompt when you first connect or use the printer.

### Required Canon driver / PPD

The project archive does **not** include the Canon G1010-specific PPD. The print engine expects a compatible file at this exact path inside the Debian container:

```text
/root/Canon_G1010.ppd
```

Install a compatible Canon G1010 driver/PPD there before attempting to print. Do not rename an unrelated printer's PPD to this filename. The general Debian printing packages installed by the setup script do not by themselves guarantee that the Canon G1010-specific driver is present.

The **Termux:API Android app** is separate from the `termux-api` package installed in Termux. Both are needed for the USB integration.

## Use the `canon` setup manager and `print` command

The two commands have separate jobs. **Do not use `print` to install or delete the project.**

### `canon` — install, update, or delete

Type this from any directory:

```bash
canon
```

The setup manager is command-based and does not show an interactive menu. Run one of these commands:

| Command | Action | What it does |
|---|---|---|
| `canon install` | Install | Installs or reinstalls the project and dependencies. |
| `canon update` | Update | Syncs to GitHub `main` and reruns the installer. |
| `canon delete` | Delete | Removes the Canon project, files, Git checkout, and commands; keeps Debian. |
| `canon delete-all` | Full delete | Also removes the Debian container and everything inside it. |
| `canon help` | Help | Shows available commands. |

These commands run without interactive prompts. `canon delete-all` is destructive: it removes all data in the Debian container. `canon update` treats GitHub `main` as authoritative and replaces tracked local changes in the checkout.


### `print` — open the interactive printing interface

After installation, type:

```bash
print
```

This starts the local web server and attempts to open the browser at `http://127.0.0.1:8765`. The interactive page is where you choose a PDF, select Normal Printing / Manual Duplex / Booklet, set pages, copies, quality and color, preview the document, and control the print job. If the browser does not open automatically, visit the address manually on the same phone.

If either command says `command not found`, close and reopen Termux, or run:

```bash
source ~/.bashrc
export PATH="$HOME/bin:$PATH"
```

### Direct server controls (optional)

```bash
cd ~/canon-print
./canon-web-status   # check status
./canon-web-stop     # stop server
./canon-web-start    # start server without opening browser
```

## Start, stop, and open the web printer

Recommended: run `print` to open the interactive web printing page.

You can also start it directly:

```bash
cd ~/canon-print
./canon-web-start
```

Open this address in the Android browser on the **same phone**:

```text
http://127.0.0.1:8765
```

Check server status:

```bash
cd ~/canon-print
./canon-web-status
```

Stop the server:

```bash
cd ~/canon-print
./canon-web-stop
```

To restart it, stop it and then start it again. Do not start multiple copies of the server.

## Printing modes

1. **Normal Printing** — one PDF page per physical side, single-sided.
2. **Manual Duplex Printing** — prints the selected pages in the existing front/back sequence and waits for you to reinsert the paper and confirm before the back pass.
3. **Booklet Printing** — prepares A4 landscape booklet imposition, two pages per side, and pads blank pages to a multiple of four.

Choose paper quality, color, page selection, and copy count in the web interface. Follow the paper-reinsertion instructions and first test the orientation with one copy. The printer cannot report reliable physical page-completion status through this script.

## Update the project

Run `canon install` to install or `canon update` to update. These management commands are non-interactive. You can also run the installer manually from the repository checkout:

```bash
cd ~/canon-g1010-printing
bash install-termux.sh
```

The updater now fetches GitHub `main` and hard-resets the checkout to that version, avoiding diverging-branch and fast-forward errors. This intentionally replaces tracked local changes in the Git checkout. If Git reports that local and remote branches have diverged, it cannot safely decide which changes to keep. Do not blindly reset a repository if you have edited files in it.

If you do **not** need any local changes in the checkout and want to replace it with the GitHub version, back up anything important first, then run:

```bash
cd ~
mv canon-g1010-printing canon-g1010-printing-backup
# Download a clean copy:
git clone https://github.com/aig66201-arch/canon-g1010-printing.git
cd canon-g1010-printing
bash install-termux.sh
```

After confirming the new version works, you may remove the backup folder. The working application copy is `~/canon-print`; the Git checkout is `~/canon-g1010-printing`.

## Uninstall and delete everything

You can uninstall with the setup manager:

Run `canon delete` to remove the Canon project while keeping Debian, or `canon delete-all` to also remove the Debian container. These commands do not prompt for confirmation. Back up documents and Debian data first.

The deletion commands provide these choices:

### Choice 1 — Remove the Canon project only

This removes:

- `~/canon-print` — the installed project, uploaded PDFs, job folders, and logs;
- `~/canon-g1010-printing` — the Git repository checkout;
- `~/bin/print` and `~/bin/canon` — the project commands;
- the PATH entries added by this project in `~/.bashrc` and `~/.profile`.

It **does not** remove shared Termux packages or the Debian container. This is the safer choice if you use Debian or the installed packages for other work.

### Choice 2 — Remove the Canon project and Debian container

This performs everything in Choice 1 and also runs:

```bash
proot-distro remove debian
```

**Warning:** This deletes all data inside the Debian container, including files and applications unrelated to Canon printing. Back up anything you need from Debian before choosing this option.

### What uninstall leaves behind

Both choices leave shared Termux packages such as Git, Python, and `proot-distro` installed. They may be used by other Termux projects, so the uninstall script intentionally does not remove them. Choice 1 also leaves the Debian container installed.

After uninstall, close and reopen Termux so the current shell no longer has a cached `print` command. The project is removed from the paths listed above; this is not a factory reset of Termux.

### Manual removal if the menu is unavailable

If the `canon` setup manager is unavailable, you can remove the project files manually. This is equivalent to the project-only removal (Choice 1):

```bash
cd ~
cd ~/canon-print 2>/dev/null && ./canon-web-stop || true
rm -rf "$HOME/canon-print"
rm -rf "$HOME/canon-g1010-printing"
rm -f "$HOME/bin/print" "$HOME/bin/canon"
```

Remove only the PATH block inserted by this project from `~/.bashrc` and `~/.profile` if it remains. The block is marked with these comments:

```bash
# >>> canon-g1010-print command >>>
export PATH="$HOME/bin:$PATH"
# <<< canon-g1010-print command <<<
```

If you also intentionally want to delete the Debian container, first make sure you have backed up its contents, then run:

```bash
proot-distro remove debian
```

Do not remove the entire `~/bin` directory or uninstall shared packages just to remove this project; other commands may use them.

## Troubleshooting
### Error: `container 'debian' already exists`

This means Debian is already registered in `proot-distro`; it is not necessary to install it again. The updated installer first tests whether it can log in to the existing container and reuses it. It only attempts installation when the container is not accessible.

If you still see this error with an older installer, update the repository and rerun setup:

```bash
cd ~/canon-g1010-printing
git fetch --depth=1 origin main
git reset --hard FETCH_HEAD
bash install-termux.sh
```

If the container exists but cannot be entered, inspect its state with:

```bash
proot-distro list
proot-distro login debian
```

Do not run `proot-distro remove debian` unless you intend to erase the entire Debian container and all data stored inside it.


### Installer reports `cp: cannot create .../.git/objects/...: Permission denied`

Older installer versions copied the repository's hidden `.git` folder into the application directory. Git pack files inside `.git/objects/pack` may have permissions that prevent copying. The installed application does not need Git metadata, so the fixed installer copies project files while explicitly excluding `.git`.

To apply the fix, update the repository checkout and rerun the installer, or download the corrected project archive. The installer now copies files into `~/canon-print` without copying `.git`:

```bash
cd ~/canon-g1010-printing
git fetch --depth=1 origin main\ngit reset --hard FETCH_HEAD
bash install-termux.sh
```

If Git cannot update because the branches diverged, back up any local edits first and follow the clean-clone instructions in [Update the project](#update-the-project). Do not delete `~/canon-print` unless you have backed up documents or jobs stored there.

### `print: command not found`

Run `source ~/.bashrc`, then `export PATH="$HOME/bin:$PATH"`. If it still fails, check that `~/bin/print` exists and is executable. You can rerun `bash ~/canon-g1010-printing/install-termux.sh` if the repository checkout is present.

### `fatal: repository ... does not exist`

Make sure you are using the real repository URL:

```text
https://github.com/aig66201-arch/canon-g1010-printing.git
```

Do not leave placeholder text such as `YOUR_GITHUB_REPOSITORY_URL` in commands or scripts.

### Git says branches have diverged / cannot fast-forward

This means the local checkout and GitHub have different commit histories. First back up local edits. If you do not need them, use the clean-clone steps in [Update the project](#update-the-project). Do not run `git reset --hard` unless you understand that it discards local tracked changes.

### Web page does not open

Run `print` to start the server and open the interactive printing page. For status, run `cd ~/canon-print && ./canon-web-status`; to stop the server, run `cd ~/canon-print && ./canon-web-stop`.

### USB printer is not detected

Check that the Termux:API Android app and the Termux `termux-api` package are both installed from compatible sources. Connect the printer through a suitable USB OTG adapter and accept the Android USB permission prompt. A USB connection and permission prompt are required; this project cannot bypass Android's USB permission system.

### Canon driver / PPD warning

The installer checks for `/root/Canon_G1010.ppd` inside Debian but does not provide that Canon-specific file. Install a compatible G1010 PPD at the required path before printing.

## Files and limitations

- Uploaded source documents: `~/canon-print/documents/<document-id>/`
- Per-job work, logs, and status: `~/canon-print/jobs/<job-id>/`
- Server log: `~/canon-print/server.log`
- Server PID file: `~/canon-print/.canon-web-server.pid`
- Print lock: `~/canon-print/.booklet-print.lock`

Uploaded PDFs remain until manually deleted or the project is uninstalled. Job folders and logs are retained for diagnosis. Do not delete the print lock while a print process may still be active; first verify that no `booklet_print.sh`, `termux-usb`, or `print_safe.py` process is running.

The browser can show USB transmission progress, but transmission completion does **not** prove that the printer physically completed every page. Check the paper output. Real hardware testing is still needed to verify USB behavior, paper feed orientation, print quality, and physical completion on your own Canon G1010.
