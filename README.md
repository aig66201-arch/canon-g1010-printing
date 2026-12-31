# Canon G1010 Termux — Local Web-Controlled Printing

This project adds a loopback-only browser control panel to the existing Canon G1010 Termux printing engine. The original terminal workflow remains available.

## Architecture

`Android browser → http://127.0.0.1:8765 → server.py → booklet_print.sh → booklet_impose.py → Ghostscript/CUPS Gutenprint → termux-usb → print_safe.py → Canon G1010`

The browser only submits validated options and job actions. It does not access USB or run printer commands.

## Existing printing modes

1. **Normal Printing** — one PDF page per physical side, single-sided.
2. **Manual Duplex Printing** — selected pages in the existing front/back sequence, with explicit paper reinsertion confirmation.
3. **Booklet Printing** — existing A4 landscape imposition, two pages per side, blank-page padding to a multiple of four.

The existing quality, color, fast B&W, page selection, copy-count, PDF imposition, Ghostscript/Gutenprint rendering and USB sender are reused. The terminal menu remains available when `booklet_print.sh` is run without `CANON_WEB_JOB_DIR`.

## Fastest fresh Termux setup (one command)

For a completely new Termux installation, install the Termux and Termux:API Android apps from the same trusted source first. Then paste this single command into Termux:

```bash
curl -fsSL https://raw.githubusercontent.com/aig66201-arch/canon-g1010-printing/main/bootstrap-termux.sh | bash
```

The bootstrap updates Termux, installs Git, downloads this repository, and launches `install-termux.sh`. The installer then installs the Termux and Debian dependencies, copies the project to `~/canon-print`, and installs the `print` menu command in `~/bin`. After setup, reopen Termux and type `print` to use the menu. Keep an internet connection available throughout the first setup.

If `curl` is not available for any reason, use the manual Git steps below.

## Fresh installation on Termux (first setup)

These steps are for a **new Termux installation with no packages or project files installed yet**.

### 1. Install the Android apps

Install **Termux** and **Termux:API** from the same trusted source (preferably F-Droid or the official Termux GitHub releases). The Android Termux:API app is separate from the `termux-api` package installed inside Termux. Do not mix app installs from different sources/signatures.

### 2. Download the project

If you prefer the manual Git installation instead of the one-command bootstrap, use your actual repository URL:

```bash
pkg update -y
pkg upgrade -y
pkg install -y git
git clone https://github.com/aig66201-arch/canon-g1010-printing.git
cd canon-g1010-printing
```

Alternatively, download the repository ZIP from GitHub, extract it in Termux, and `cd` into the extracted folder.

### 3. Run the one-command installer

```bash
bash install-termux.sh
```

The installer:
- updates and upgrades Termux packages;
- installs Termux Python, `proot-distro`, Git and Termux:API command support;
- installs the Python `rich` package used by the progress display;
- copies the project into `~/canon-print`;
- installs a Debian container if one is not already present;
- updates Debian and installs Python, pypdf, Ghostscript, CUPS and Gutenprint packages;
- checks whether the expected Canon G1010 PPD is present.

The first run needs an internet connection and can take several minutes. Accept Android USB permission prompts when they appear.

### 4. Start the web server

```bash
cd ~/canon-print
./canon-web-start
```

Open **http://127.0.0.1:8765** in the Android browser on the same phone.

### Driver requirement

The print engine expects this file inside Debian:

```text
/root/Canon_G1010.ppd
```

That PPD is **not included in this project archive**. The installer installs the general Debian printing tools and checks for the file, but it cannot guarantee that the Canon G1010-specific driver is installed. Obtain a compatible driver/PPD for the Canon G1010 and install it at that exact Debian path before attempting to print. Do not rename an unrelated printer PPD to make the check pass.

The Android **Termux:API app** must also be installed, in addition to the Termux `termux-api` package, for USB access to work.

## Interactive `print` command (menu controls)

After installation, close and reopen Termux (or run `source ~/.bashrc`). Then type `print` from any directory. Choose either the number or letter shown in the menu:

- `1` / `I` — install or update from the GitHub repository;
- `2` / `S` — start the local web-print server;
- `3` / `T` — stop the server;
- `4` / `C` — check server status;
- `5` / `U` — uninstall/delete the project;
- `6` / `Q` — quit.

The uninstall menu offers two removal levels. The first removes the project folder (`~/canon-print`, including stored documents and jobs), the Git checkout (`~/canon-g1010-printing`) and the `print` command. The second does the same and also removes the `debian` proot-distro container; **this deletes all data inside that Debian container**, including anything unrelated that you stored there. Both options leave shared Termux packages installed (such as Git, Python and proot-distro), because those packages may be used by other scripts. The uninstall asks you to type `DELETE` before proceeding.

## Start / stop / status

From Termux:

```bash
cd ~/canon-print
./canon-web-start
./canon-web-status
```

Open this address in the Android browser on the same phone:

**http://127.0.0.1:8765**

Stop the web server:

```bash
./canon-web-stop
```

Restart it:

```bash
./canon-web-stop
./canon-web-start
```

The server binds only to `127.0.0.1`. It is not intended to be accessed from another device on Wi-Fi. The service has no cloud dependency and the web assets are stored locally.

## Web workflow

1. Select a PDF. The browser displays a local native PDF preview.
2. The file is uploaded once to the local Termux server for validation and page counting.
3. Choose Normal, Manual Duplex or Booklet mode.
4. Choose pages, quality, color and copies.
5. Start the job. The server creates an isolated job folder and launches the existing `booklet_print.sh` engine in a non-interactive mode.
6. For Manual Duplex and Booklet, the job pauses after the front pass. Reinsert the paper and press **Continue Printing Back Side** in the browser.
7. Refreshing or closing the browser does not send a continuation request. The browser can reconnect to the active job using its saved job ID.

## Job and file storage

- Uploaded source documents: `~/canon-print/documents/<document-id>/`
- Per-job work, logs and status: `~/canon-print/jobs/<job-id>/`
- Server log: `~/canon-print/server.log`
- Server PID file: `~/canon-print/.canon-web-server.pid`
- Existing global print lock: `~/canon-print/.booklet-print.lock`

Uploaded source PDFs are retained until manually removed from the documents directory. Per-job files and logs are retained for diagnosis; remove old job folders only after confirming no job process is using them. The server does not delete original documents.

The existing global lock still prevents overlapping printer jobs. If the terminal or server is force-killed, do not remove `.booklet-print.lock` until you have verified no `booklet_print.sh`, `termux-usb` or `print_safe.py` process is active.

## Progress and completion semantics

The browser polls the local server once per second. It shows the existing USB sender's byte progress, copy information, current stage and job log.

**USB transmission completion is not proof of physical print completion.** The G1010 does not provide confirmed page-completion feedback through this script. Check the physical output.

## Manual paper reinsertion

The web page waits for an explicit confirmation before the back pass. Follow the physical paper orientation established by a one-copy test on the actual G1010. The script cannot sense sheet orientation or detect whether paper was correctly reinserted.

## Cancellation and recovery

- Cancel requests signal the active print process group and prevent a not-yet-started back pass.
- Pages already physically printed or transmitted cannot be recalled.
- USB transmission is not automatically retried after an uncertain failure, to avoid duplicate pages.
- If the server restarts while a child print process is still alive, it does not launch a duplicate. Existing job state is retained and can still accept a valid back-pass confirmation.
- If the server restarts after the print process has ended but before it recorded the final result, the job is marked interrupted rather than guessed complete.
- Browser disconnection does not cancel a job.

## Important limitations / hardware verification

Automated checks can verify syntax, local HTTP behavior, document validation wiring, PDF page preparation and state transitions. They cannot certify the real USB endpoint, Android USB permission prompt behavior, printer feed orientation, ink output or physical completion.

A connected Canon G1010 and USB OTG adapter are required to verify:
- actual USB permission and endpoint selection;
- Normal, Manual Duplex and Booklet physical output;
- back-side reinsertion orientation;
- disconnect/cancel behavior during real USB transmission.

Do a one-copy paper-orientation test before using multiple copies.
