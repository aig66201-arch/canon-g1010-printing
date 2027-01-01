#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

BASE="$HOME/canon-print"
INPUT="${1:-}"
WEB_JOB_DIR="${CANON_WEB_JOB_DIR:-}"
if [ -n "$WEB_JOB_DIR" ]; then
    mkdir -p "$WEB_JOB_DIR"
    PAYLOAD="$WEB_JOB_DIR/payload.bin"
    LOG="$WEB_JOB_DIR/render.log"
    HANDLER="$BASE/booklet-handler.sh"
    PROGRESS="$WEB_JOB_DIR/progress.txt"
    USB_LOG="$WEB_JOB_DIR/usb-transfer.log"
    FRONT="$WEB_JOB_DIR/booklet-front.pdf"
    BACK="$WEB_JOB_DIR/booklet-back.pdf"
    STATUS_FILE="$WEB_JOB_DIR/status.json"
else
    PAYLOAD="$BASE/booklet-payload.bin"
    LOG="$BASE/booklet-render.log"
    HANDLER="$BASE/booklet-handler.sh"
    PROGRESS="$BASE/progress.txt"
    USB_LOG="$BASE/usb-transfer.log"
    FRONT="$BASE/booklet-front.pdf"
    BACK="$BASE/booklet-back.pdf"
    STATUS_FILE=""
fi
LOCK_DIR="$BASE/.booklet-print.lock"
WEB_MODE=0
WORK_DIR="$BASE"
[ -n "$WEB_JOB_DIR" ] && { WEB_MODE=1; WORK_DIR="$WEB_JOB_DIR"; }
cfg() { python3 - "$WEB_JOB_DIR/job.json" "$1" <<'PYCFG'
import json,sys
try:
 d=json.load(open(sys.argv[1],encoding='utf-8')); v=d.get(sys.argv[2], '')
 if isinstance(v,bool): v='1' if v else '0'
 print(v)
except Exception: print('')
PYCFG
}
stage() {
  [ "$WEB_MODE" = 1 ] || return 0
  python3 - "$STATUS_FILE" "$1" "$2" <<'PYSTAGE'
import json,os,sys,time
p,stage,detail=sys.argv[1:]
try: d=json.load(open(p,encoding='utf-8'))
except Exception: d={}
d.update(stage=stage,detail=detail,updated_at=time.time())
if stage == 'waiting_reinsertion': d['state']='waiting_reinsertion'
elif stage not in ('completed','failed','cancelled'): d['state']='running'
t=p+'.tmp'; open(t,'w',encoding='utf-8').write(json.dumps(d)); os.replace(t,p)
PYSTAGE
}

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    echo "Another printing job may already be running."
    echo "If a previous job was interrupted, verify no print process is active before removing: $LOCK_DIR"
    exit 1
fi
cleanup() {
    if [ "$WEB_MODE" = 0 ]; then rm -f "$FRONT" "$BACK" "$BASE"/booklet-payload.* "$PAYLOAD" "$LOG" "$PROGRESS" "$PROGRESS.tmp"; fi
    rmdir "$LOCK_DIR" 2>/dev/null || true
}
trap cleanup EXIT
trap 'echo; echo "Printing cancelled. Any incomplete physical copy must be checked manually."; exit 130' INT TERM

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
fail() { printf "${RED}ERROR: %s${NC}\n" "$*" >&2; exit 1; }

[ -f "$INPUT" ] || fail "Input PDF not found."
[ -f "$BASE/print_safe.py" ] || fail "USB sender is missing."
[ -f "$BASE/progress_helper.py" ] || fail "Progress helper is missing."
command -v proot-distro >/dev/null 2>&1 || fail "proot-distro is missing."
command -v termux-usb >/dev/null 2>&1 || fail "termux-usb is missing."

printf "\n${CYAN}===== CANON G1010 PRINTING =====${NC}\n"
echo "Selected file: $(basename "$INPUT")"
if [ "$WEB_MODE" = 1 ]; then
  MODE="$(cfg mode)"; PAGE_SPEC="$(cfg pages)"; Q="$(cfg quality)"; C="$(cfg color)"; COPIES="$(cfg copies)"
  MODE_CHOICE=0
  case "$MODE" in normal) MODE_NAME="Normal Printing";; manual) MODE_NAME="Manual Duplex Printing";; booklet) MODE_NAME="Booklet Printing";; *) fail "Invalid web printing mode.";; esac
  [ -n "$PAGE_SPEC" ] || PAGE_SPEC=all
  [ -n "$Q" ] || Q=1; [ -n "$C" ] || C=1; [ -n "$COPIES" ] || COPIES=1
else
  echo
  echo "===== PRINTING MODE ====="
  echo "1) Normal Printing - one page per side, single-sided"
  echo "2) Manual Duplex Printing - one page per side, front and back"
  echo "3) Booklet Printing - two pages per side, front and back"
  read -rp "Choose printing mode [3]: " MODE_CHOICE
  MODE_CHOICE="${MODE_CHOICE:-3}"
  case "$MODE_CHOICE" in
  1) MODE=normal; MODE_NAME="Normal Printing" ;;
  2) MODE=manual; MODE_NAME="Manual Duplex Printing" ;;
  3) MODE=booklet; MODE_NAME="Booklet Printing" ;;
  *) fail "Invalid printing mode." ;;
  esac
fi
stage preparing_pdf "Validating PDF and preparing page sequences"

PAGE_COUNT="$(proot-distro login debian --bind "$INPUT:/tmp/booklet-count.pdf" -- bash -lc 'gs -q -dNODISPLAY -c "(/tmp/booklet-count.pdf) (r) file runpdfbegin pdfpagecount = quit"' 2>/dev/null | tail -n 1 | tr -cd '0-9')"
[[ "$PAGE_COUNT" =~ ^[0-9]+$ ]] && (( PAGE_COUNT > 0 )) || fail "Cannot read the PDF page count. Check Debian and Ghostscript."
echo
echo "===== PAGE SELECTION ====="
echo "PDF contains $PAGE_COUNT pages."
if [ "$WEB_MODE" = 0 ]; then
  echo "Enter page numbers/ranges (example: 1,3-7,10). Leave blank for all pages."
  read -r -p "Pages to print [all]: " PAGE_SPEC
  PAGE_SPEC="${PAGE_SPEC//[[:space:]]/}"; PAGE_SPEC="${PAGE_SPEC:-all}"
fi

echo
echo "===== PRINT QUALITY ====="
echo "1) Draft - 300 DPI"; echo "2) Standard - 600 DPI"; echo "3) High - 600 DPI photo-highest mode"
if [ "$WEB_MODE" = 0 ]; then read -rp "Choose quality [1]: " Q; Q="${Q:-1}"; fi
case "$Q" in
1) RES="300dpi"; GS_DPI=300; QUALITY="None"; QUALITY_NAME="Draft" ;;
2) RES="602x600dpi"; GS_DPI=600; QUALITY="Standard"; QUALITY_NAME="Standard" ;;
3) RES="603x600dpi"; GS_DPI=600; QUALITY="Standard"; QUALITY_NAME="High" ;;
*) fail "Invalid quality selection." ;;
esac

echo
echo "===== COLOR MODE ====="
echo "1) Color"; echo "2) Grayscale"; echo "3) Fast Black & White - 300 DPI"
if [ "$WEB_MODE" = 0 ]; then read -rp "Choose color mode [1]: " C; C="${C:-1}"; fi
case "$C" in
1) COLOR_ARGS="ColorModel=RGB StpInkType=CMYK"; GS_COLOR=1; COLOR_NAME="Color" ;;
2) COLOR_ARGS="ColorModel=Gray StpInkType=Gray"; GS_COLOR=0; COLOR_NAME="Grayscale" ;;
3) COLOR_ARGS="ColorModel=Gray StpInkType=Gray"; GS_COLOR=0; COLOR_NAME="Fast Black & White"; RES="300dpi"; GS_DPI=300; QUALITY="None"; QUALITY_NAME="Fast Draft B&W" ;;
*) fail "Invalid color selection." ;;
esac
if [ "$WEB_MODE" = 0 ]; then read -rp "Number of copies [1]: " COPIES; COPIES="${COPIES:-1}"; fi
[[ "$COPIES" =~ ^[0-9]+$ ]] && (( COPIES >= 1 && COPIES <= 99 )) || fail "Copies must be from 1 to 99."

# Prepare mode-specific pass PDFs once; no imposition is applied to normal/manual.
echo
echo "Preparing $MODE_NAME pages..."
proot-distro login debian \
  --bind "$INPUT:/tmp/booklet-source.pdf" \
  --bind "$BASE/booklet_impose.py:/tmp/booklet_impose.py" \
  --bind "$WORK_DIR:/tmp/booklet-work" \
  -- bash -lc 'python3 /tmp/booklet_impose.py "$1" /tmp/booklet-source.pdf "$2" /tmp/booklet-work/booklet-front.pdf /tmp/booklet-work/booklet-back.pdf' \
  _ "$MODE" "$PAGE_SPEC" || fail "PDF preparation failed. No pages were sent to the printer."
[ -s "$FRONT" ] || fail "Front/single-side PDF was not created."
if [ "$MODE" != normal ]; then [ -s "$BACK" ] || fail "Back-side PDF was not created."; fi

count_pdf() { proot-distro login debian --bind "$1:/tmp/booklet-side.pdf" -- bash -lc 'gs -q -dNODISPLAY -c "(/tmp/booklet-side.pdf) (r) file runpdfbegin pdfpagecount = quit"' 2>/dev/null | tail -n 1 | tr -cd '0-9'; }
FRONT_PAGES="$(count_pdf "$FRONT")"; [[ "$FRONT_PAGES" =~ ^[0-9]+$ ]] && (( FRONT_PAGES > 0 )) || fail "Could not count prepared front pages."
BACK_PAGES=0
if [ "$MODE" != normal ]; then BACK_PAGES="$(count_pdf "$BACK")"; [[ "$BACK_PAGES" =~ ^[0-9]+$ ]] || fail "Could not count prepared back pages."; fi

# Existing booklet rendering remains landscape; normal/manual use portrait A4.
if [ "$MODE" = booklet ]; then GS_WIDTH=842; GS_HEIGHT=595; ORIENTATION=Landscape; else GS_WIDTH=595; GS_HEIGHT=842; ORIENTATION=Portrait; fi

echo
echo "===== JOB SUMMARY ====="
echo "Mode:           $MODE_NAME"; echo "File:           $(basename "$INPUT")"; echo "Page selection: $PAGE_SPEC"
echo "Quality:        $QUALITY_NAME"; echo "Color mode:     $COLOR_NAME"; echo "Copies:         $COPIES"
echo "Front pages:    $FRONT_PAGES"; [ "$MODE" = normal ] || echo "Back pages:     $BACK_PAGES"
echo; [ "$MODE" = normal ] || echo "The back pass requires manual paper reinsertion."
if [ "$WEB_MODE" = 0 ]; then
  read -rp "Start printing? [y/N]: " CONFIRM
  case "${CONFIRM:-N}" in [yY]|[yY][eE][sS]) ;; *) echo "Cancelled. Nothing was sent to the printer."; exit 0 ;; esac
fi
stage waiting_usb "Checking USB printer and permission"

USB_LIST="$(termux-usb -l 2>/dev/null || true)"
DEV_PATH="$(printf '%s\n' "$USB_LIST" | grep -oE '/dev/bus/usb/[0-9]+/[0-9]+' | head -n 1 || true)"
[ -n "$DEV_PATH" ] || fail "No USB printer detected. Connect the Canon using OTG."
echo "USB device: $DEV_PATH"
termux-usb -r "$DEV_PATH" || fail "USB permission was not granted."

render_side() {
  local PDF="$1" LABEL="$2" TMP
  TMP="$(mktemp "$WORK_DIR/payload.XXXXXX")" || return 1
  rm -f "$LOG"
  stage rendering "Rendering $LABEL"
  echo; echo "Rendering $LABEL..."
  if proot-distro login debian --bind "$PDF:/tmp/booklet-render.pdf" -- bash -lc "
      set -o pipefail
      export PPD=/root/Canon_G1010.ppd
      gs -q -dNOPAUSE -dBATCH -sDEVICE=cups -dDEVICEWIDTHPOINTS=${GS_WIDTH} -dDEVICEHEIGHTPOINTS=${GS_HEIGHT} -dFIXEDMEDIA -dPDFFitPage -dAutoRotatePages=/None -r${GS_DPI} -dcupsColorSpace=${GS_COLOR} -dcupsBitsPerColor=8 -sOutputFile=- /tmp/booklet-render.pdf |
      /usr/lib/cups/filter/rastertogutenprint.5.3 '1' 'root' 'Canon Print' '1' 'PageSize=A4 Orientation=${ORIENTATION} Resolution=${RES} StpQuality=${QUALITY} ${COLOR_ARGS}'
    " > "$TMP" 2> "$LOG"; then :; else grep -v 'DEBUG2: Gutenprint:' "$LOG" | tail -n 35; rm -f "$TMP"; return 1; fi
  if [ "$(wc -c < "$TMP")" -lt 1000 ]; then echo "Rendered payload is empty or invalid."; rm -f "$TMP"; return 1; fi
  mv "$TMP" "$PAYLOAD"
  echo "Payload ready: $(wc -c < "$PAYLOAD") bytes"
  stage sending "Payload rendered for $LABEL"
}

send_side() {
  local LABEL="$1" COPY="$2" SIDE_PAGES="$3" USB_STATUS=0
  USB_LIST="$(termux-usb -l 2>/dev/null || true)"
  DEV_PATH="$(printf '%s\n' "$USB_LIST" | grep -oE '/dev/bus/usb/[0-9]+/[0-9]+' | head -n 1 || true)"
  [ -n "$DEV_PATH" ] || fail "USB printer disconnected."
  cat > "$HANDLER" <<HANDLER_SCRIPT
#!/data/data/com.termux/files/usr/bin/bash
exec python3 "$HOME/canon-print/print_safe.py" "\$1" "$PAYLOAD" "$SIDE_PAGES" "$COPY" "$COPIES" "$PROGRESS"
HANDLER_SCRIPT
  chmod +x "$HANDLER"
  rm -f "$PROGRESS" "$PROGRESS.tmp" "$USB_LOG"
  echo "Sending $LABEL for copy $COPY of $COPIES..."
  stage sending "$LABEL; copy $COPY of $COPIES; $SIDE_PAGES pages"
  if python "$BASE/progress_helper.py" transfer --progress "$PROGRESS" --log "$USB_LOG" -- termux-usb -e "$HANDLER" "$DEV_PATH"; then USB_STATUS=0; else USB_STATUS=$?; fi
  [ ! -s "$USB_LOG" ] || grep -v 'Printing:' "$USB_LOG" | tail -n 20
  (( USB_STATUS == 0 )) || fail "$LABEL transfer failed. Stopping to avoid duplicate pages."
}

for ((COPY=1; COPY<=COPIES; COPY++)); do
  echo; printf "${YELLOW}===== COPY %d OF %d =====${NC}\n" "$COPY" "$COPIES"
  render_side "$FRONT" "front/single-sided pages" || fail "Front/single-side rendering failed."
  send_side "front/single-sided pages" "$COPY" "$FRONT_PAGES"
  if [ "$MODE" != normal ] && (( BACK_PAGES > 0 )); then
    echo; printf "${YELLOW}FRONT PASS COMPLETE${NC}\n"
    echo "1. Collect the printed sheets and keep them in order."
    echo "2. Reinsert the entire stack into the paper tray."
    echo "3. Follow the printer's tested feed orientation; do not rotate individual sheets."
    if [ "$WEB_MODE" = 1 ]; then
      stage waiting_reinsertion "Front-side transmission finished. Waiting for browser confirmation."
      echo "Waiting for browser confirmation before back-side printing..."
      while [ ! -f "$WEB_JOB_DIR/continue" ]; do
        [ ! -f "$WEB_JOB_DIR/cancel" ] || fail "Cancelled before the back pass. The copy is incomplete."
        sleep 0.25
      done
      rm -f "$WEB_JOB_DIR/continue"
    else
      read -rp "When the stack is reinserted, press Enter for the back pass (q to stop): " FLIP
      [[ "${FLIP:-}" != q && "${FLIP:-}" != Q ]] || fail "Stopped before the back pass. The copy is incomplete."
    fi
    render_side "$BACK" "back-side pages" || fail "Back-side rendering failed."
    send_side "back-side pages" "$COPY" "$BACK_PAGES"
  fi
done

stage transmission_complete "All selected payloads were transmitted; physical completion is not confirmed."
echo; printf "${GREEN}All selected printing passes were transmitted.${NC}\n"
echo "Check the physical output before starting another large job."
