#!/usr/bin/env python3
"""PM PRINT shared animation helper. Rich is MIT-licensed."""
import argparse
import os
import re
import subprocess
import sys
import time
from pathlib import Path

from rich.console import Console
from rich.progress import (
    BarColumn, Progress, SpinnerColumn, TaskProgressColumn,
    TextColumn, TimeElapsedColumn,
)

def watch(pid, name):
    """Show a spinner while an existing rendering process runs."""
    console = Console()
    with Progress(
        SpinnerColumn(),
        TextColumn("[bold cyan]{task.description}"),
        TimeElapsedColumn(),
        console=console,
        refresh_per_second=8,
    ) as progress:
        task = progress.add_task(name, total=None)
        proc_path = Path(f"/proc/{pid}/stat")
        while True:
            try:
                stat = proc_path.read_text()
                # Process state follows the final ')' in the command name.
                state = stat[stat.rfind(")") + 2:].split()[0]
                if state == "Z":
                    break
            except (OSError, IndexError):
                break
            time.sleep(0.1)
        progress.update(task, description=f"[green]{name} — finished")

def transfer(progress_path, log_path, command):
    """Run the USB command and display real byte counts from the sender."""
    console = Console()
    progress_file = Path(progress_path)

    with open(log_path, "w", encoding="utf-8") as log:
        proc = subprocess.Popen(
            command, stdout=log, stderr=subprocess.STDOUT
        )
        with Progress(
            SpinnerColumn(),
            TextColumn("[bold cyan]{task.description}"),
            BarColumn(),
            TaskProgressColumn(),
            TextColumn("{task.fields[detail]}"),
            TimeElapsedColumn(),
            console=console,
            refresh_per_second=8,
        ) as progress:
            task = progress.add_task(
                "Sending data to printer", total=None,
                detail="Waiting for transfer data",
            )
            last_line = ""
            try:
                while proc.poll() is None:
                    try:
                        line = progress_file.read_text(
                            encoding="utf-8", errors="replace"
                        ).strip()
                    except OSError:
                        line = ""

                    if line and line != last_line:
                        last_line = line
                        match = re.search(
                            r"(\d+)\s*/\s*(\d+)\s*bytes", line
                        )
                        if match:
                            done, total = map(int, match.groups())
                            if total > 0:
                                progress.update(
                                    task, total=total,
                                    completed=min(done, total),
                                    detail=f"{done:,} / {total:,} bytes",
                                )
                        else:
                            progress.update(task, detail=line[:80])
                    time.sleep(0.1)

                code = proc.wait()
            except KeyboardInterrupt:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
                progress.update(
                    task, description="[yellow]Transfer interrupted"
                )
                return 130

            if code == 0:
                current = progress.tasks[0]
                if current.total is not None:
                    progress.update(task, completed=current.total)
                progress.update(
                    task,
                    description="[bold green]USB transfer command finished",
                    detail="Check printer output to confirm completion",
                )
            else:
                progress.update(
                    task, description="[bold red]USB transfer failed",
                    detail=f"Exit code {code}",
                )
            return code

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="mode", required=True)

    w = sub.add_parser("watch")
    w.add_argument("--pid", required=True, type=int)
    w.add_argument("--name", required=True)

    t = sub.add_parser("transfer")
    t.add_argument("--progress", required=True)
    t.add_argument("--log", required=True)
    t.add_argument("command", nargs=argparse.REMAINDER)

    args = parser.parse_args()
    if args.mode == "watch":
        watch(args.pid, args.name)
        return

    command = args.command
    if command and command[0] == "--":
        command = command[1:]
    if not command:
        parser.error("Missing command after --")
    sys.exit(transfer(args.progress, args.log, command))

if __name__ == "__main__":
    main()
