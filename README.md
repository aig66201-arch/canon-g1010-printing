# Canon G1010 Printing for Termux

## Main menu

Run:

```bash
canon
```

The menu is intentionally simple:

1. **Web UI** — starts the local print server and opens `http://127.0.0.1:8765`.
2. **Print** — asks for a PDF path, then starts the interactive terminal print workflow.
3. **Exit** — closes the menu.

You can also run `print` to open the Web UI directly.

## One-folder layout

The installed application and its persistent data live in one folder:

```text
~/canon-print/
```

That folder contains the web server, print scripts, uploaded documents, job data and logs. The `canon` and `print` command launchers are placed in `~/bin` so they can be run from any directory; there is no permanent Git checkout or second application folder.

## Install

Install Termux and the Termux:API Android app from the same trusted distribution source. In Termux, run:

```bash
curl -fsSL https://raw.githubusercontent.com/aig66201-arch/canon-g1010-printing/main/bootstrap-termux.sh | bash
```

When installation finishes, reopen Termux or run `source ~/.bashrc`, then type `canon`.

## Update

Run:

```bash
canon update
```

The updater downloads the latest `main` branch into a temporary staging directory, runs the installer, refreshes `~/canon-print` and removes the staging directory. Your documents and job folders are retained because the installer does not overwrite those folders. The update replaces application scripts with the latest repository version.

## Printing requirements

- Connect the Canon G1010 using a suitable USB OTG adapter and approve Android's USB permission prompt.
- Install the Termux:API Android app and the Termux package with `pkg install termux-api`.
- A compatible Canon G1010 PPD must be installed at `/root/Canon_G1010.ppd` inside Debian. It is not bundled in this archive.
- Debian, Ghostscript, CUPS, Gutenprint, Python and pypdf are installed by setup.
- Test with one copy first. USB transmission completion does not prove that the printer physically completed every page.

## Web UI

The server listens only on the phone at `127.0.0.1:8765`. Select a PDF, preview it, choose Normal / Manual Duplex / Booklet mode, configure pages, copies, quality and color, then start the job. For manual duplex, follow the on-screen paper reinsertion prompt.

If the browser does not open automatically, open `http://127.0.0.1:8765` manually.

## Maintenance

```bash
canon update       # update to latest GitHub main
canon install      # same as update
canon delete       # remove Canon app and launchers; keep Debian
canon delete-all   # also remove the entire Debian container and all its data
```

`canon delete-all` is destructive. Back up anything important in Debian first.

## Troubleshooting

- **`canon: command not found`**: run `source ~/.bashrc`, then `export PATH="$HOME/bin:$PATH"`.
- **Web UI not opening**: run `canon`, choose `1`, then open `http://127.0.0.1:8765`.
- **USB not detected**: verify the Termux:API Android app and `termux-api` package are installed from compatible sources, reconnect OTG and approve the permission prompt.
- **PPD warning**: install a genuine compatible Canon G1010 PPD at `/root/Canon_G1010.ppd` inside Debian. Do not rename an unrelated printer driver.
