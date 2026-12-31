#!/usr/bin/env python3
import sys
import os
import ctypes
import fcntl
import struct
import time

if len(sys.argv) < 3:
    sys.stderr.write("[!] Usage: print_safe.py <fd> <bin_file>\n")
    sys.exit(1)

try:
    fd = int(sys.argv[1])
except ValueError:
    sys.stderr.write("[!] Invalid File Descriptor.\n")
    sys.exit(1)

bin_path = sys.argv[2]
try:
    page_count = max(0, int(sys.argv[3])) if len(sys.argv) > 3 else 0
    copy_no = max(1, int(sys.argv[4])) if len(sys.argv) > 4 else 1
    copies_total = max(1, int(sys.argv[5])) if len(sys.argv) > 5 else 1
except ValueError:
    page_count, copy_no, copies_total = 0, 1, 1
if not os.path.exists(bin_path):
    sys.stderr.write(f"[!] Binary payload not found: {bin_path}\n")
    sys.exit(1)

with open(bin_path, "rb") as f:
    payload = f.read()

total = len(payload)
if total == 0:
    sys.stderr.write("[!] Error: Payload file is 0 bytes.\n")
    sys.exit(1)

def get_bulk_out_ep(fd_num):
    try:
        desc = os.pread(fd_num, 1024, 0)
        if desc and len(desc) >= 18:
            idx = desc[0]
            iface = 0
            while idx < len(desc):
                length = desc[idx]
                if length == 0 or idx + length > len(desc): break
                dtype = desc[idx + 1]
                if dtype == 4:
                    iface = desc[idx + 2]
                elif dtype == 5:
                    ep_addr = desc[idx + 2]
                    ep_attr = desc[idx + 3]
                    if (ep_attr & 0x03) == 2 and (ep_addr & 0x80) == 0:
                        return ep_addr, iface
                idx += length
    except Exception:
        pass
    return None, None

out_ep, iface_num = get_bulk_out_ep(fd)
if out_ep is None:
    sys.stderr.write("[!] Could not identify a USB bulk OUT endpoint from the device descriptors. Refusing to guess endpoint 0x01.\n")
    sys.exit(1)
sys.stderr.write(f"[*] USB Bulk OUT Endpoint: 0x{out_ep:02X} (Interface {iface_num})\n")

class USBDEVFS_BULKTRANSFER(ctypes.Structure):
    _fields_ = [
        ("ep", ctypes.c_uint),
        ("len", ctypes.c_uint),
        ("timeout", ctypes.c_uint),
        ("data", ctypes.c_void_p),
    ]

bulk_size = ctypes.sizeof(USBDEVFS_BULKTRANSFER)
USBDEVFS_BULK = (3 << 30) | (bulk_size << 16) | (ord('U') << 8) | 2
USBDEVFS_CLAIMINTERFACE = (2 << 30) | (4 << 16) | (ord('U') << 8) | 15
USBDEVFS_RELEASEINTERFACE = (2 << 30) | (4 << 16) | (ord('U') << 8) | 16

iface_buf = struct.pack("I", iface_num)
try:
    fcntl.ioctl(fd, USBDEVFS_CLAIMINTERFACE, iface_buf)
except Exception:
    pass

chunk_size = 16384  # 16 KB chunks
delay = 0.03        # 30 ms inter-chunk delay
timeout_ms = 30000  # Extended 30-second timeout for mid-page ink drying/head sweeps

buf = ctypes.create_string_buffer(payload)
buf_ptr = ctypes.addressof(buf)

offset = 0
failed = False
retries = 0
max_retries = 10

sys.stderr.write(f"[*] Transmitting {total} bytes payload to Canon G1010...\n")

progress_path = sys.argv[6] if len(sys.argv) > 6 else ""

while offset < total:
    cur_len = min(chunk_size, total - offset)
    bulk = USBDEVFS_BULKTRANSFER()
    bulk.ep = out_ep
    bulk.len = cur_len
    bulk.timeout = timeout_ms
    bulk.data = buf_ptr + offset

    try:
        transferred = fcntl.ioctl(fd, USBDEVFS_BULK, bulk)
        # USBDEVFS_BULK returns the actual transferred byte count. Advance
        # only by bytes accepted; a zero/invalid count is treated as failure.
        if not isinstance(transferred, int) or transferred <= 0 or transferred > cur_len:
            raise OSError(f"Invalid USB transfer count: {transferred!r}")
        offset += transferred
        retries = 0
        if transferred < cur_len:
            # Retry the remaining bytes from the updated offset.
            time.sleep(delay)
        else:
            time.sleep(delay)
    except Exception as e:
        retries += 1
        if retries > max_retries:
            sys.stderr.write(f"\n[!] USB Write Error at offset {offset}: {e}\n")
            failed = True
            break
        sys.stderr.write(f"\n[*] Printer buffer full, waiting... (retry {retries}/{max_retries})\n")
        time.sleep(1.0)

    ratio = min(1.0, offset / total)
    pct = ratio * 100.0

    # Ten-cell bar with fractional block animation.
    units = ratio * 10
    full = min(10, int(units))
    fraction = units - full
    partials = "▏▎▍▌▋▊▉"
    partial = ""
    if full < 10 and fraction > 0:
        part_index = min(6, int(fraction * 7))
        if part_index >= 0:
            partial = partials[part_index]
    bar = "█" * full + partial
    used = full + (1 if partial else 0)
    bar += "░" * max(0, 10 - used)

    page_text = ""
    if page_count > 0:
        estimated_page = min(page_count, max(1, int(ratio * page_count) + 1))
        page_text = f" | Page ~{estimated_page} of {page_count}"

    line = (
        f"Printing: {bar} {pct:6.2f}%"
        f"{page_text} | Copy {copy_no} of {copies_total}"
        f" | {offset}/{total} bytes"
    )
    if progress_path:
        try:
            tmp = progress_path + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                f.write(line)
            os.replace(tmp, progress_path)
        except OSError:
            pass
    else:
        sys.stderr.write("\\r" + line)
        sys.stderr.flush()

sys.stderr.write("\n")

try:
    fcntl.ioctl(fd, USBDEVFS_RELEASEINTERFACE, iface_buf)
except Exception:
    pass

if not failed and offset >= total:
    sys.stderr.write("[✔] Complete payload sent to printer!\n")
else:
    sys.stderr.write("[!] Transfer halted before completion.\n")
    sys.exit(1)
