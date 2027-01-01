#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
APP="$HOME/canon-print"
pause(){ echo; read -r -p "Press Enter to continue..." _ || true; }
status(){
 if [ -x "$APP/canon-web-status" ]; then "$APP/canon-web-status"; else echo "Web UI: NOT INSTALLED"; fi
}
web_menu(){
 while true; do
  echo
  echo "========== WEB UI =========="
  printf "Current status: "; status
  echo "1. Start Web"
  echo "2. Stop Web"
  echo "3. Back"
  echo "0. Exit"
  read -r -p "Choose an option: " c || exit 0
  case "$c" in
   1) "$APP/canon-web-start"; command -v termux-open-url >/dev/null 2>&1 && termux-open-url http://127.0.0.1:8765 >/dev/null 2>&1 || true; pause ;;
   2) "$APP/canon-web-stop"; pause ;;
   3) return ;;
   0) echo "Goodbye."; exit 0 ;;
   *) echo "Invalid option. Choose 1, 2, 3, or 0." ;;
  esac
 done
}
pick_pdf(){
 local dirs=("$HOME/storage/downloads" "$APP/Canon" "$APP/documents")
 local files=() f d i=0 choice
 for d in "${dirs[@]}"; do
  [ -d "$d" ] || continue
  while IFS= read -r -d '' f; do files+=("$f"); done < <(find "$d" -maxdepth 2 -type f \( -iname '*.pdf' \) -print0 2>/dev/null)
 done
 if [ "${#files[@]}" -eq 0 ]; then
  echo "No PDF files found in Downloads, ~/canon-print/Canon, or ~/canon-print/documents."
  echo "Put PDFs in one of those folders and try again."
  return 1
 fi
 echo
 echo "========== AVAILABLE PDF FILES =========="
 for f in "${files[@]}"; do ((i+=1)); printf "%2d. %s\n" "$i" "${f/#$HOME/~}"; done
 echo "0. Back"
 read -r -p "Select PDF number: " choice || return 1
 [[ "$choice" =~ ^[0-9]+$ ]] || { echo "Invalid selection."; return 1; }
 [ "$choice" -eq 0 ] && return 1
 [ "$choice" -ge 1 ] && [ "$choice" -le "${#files[@]}" ] || { echo "Invalid selection."; return 1; }
 "$APP/booklet_print.sh" "${files[$((choice-1))]}"
}
manual_pdf(){
 local path
 read -r -p "Enter full PDF path (or 0 to go back): " path || return
 [ "$path" = 0 ] && return
 path="${path/#\~/$HOME}"
 [ -f "$path" ] || { echo "File not found: $path"; pause; return; }
 "$APP/booklet_print.sh" "$path"
}
print_menu(){
 while true; do
  echo
  echo "========== PRINT =========="
  echo "1. Print Download/Canon folder"
  echo "2. Print (enter PDF path)"
  echo "3. Back"
  echo "0. Exit"
  read -r -p "Choose an option: " c || exit 0
  case "$c" in
   1) pick_pdf || true; pause ;;
   2) manual_pdf; pause ;;
   3) return ;;
   0) echo "Goodbye."; exit 0 ;;
   *) echo "Invalid option. Choose 1, 2, 3, or 0." ;;
  esac
 done
}
[ -d "$APP" ] || { echo "Canon is not installed. Run: canon install"; exit 1; }
while true; do
 echo
 echo "===================================="
 echo "       CANON G1010 PRINT MANAGER"
 echo "===================================="
 echo "1. Web UI"
 echo "2. Print"
 echo "0. Exit"
 read -r -p "Choose an option: " c || exit 0
 case "$c" in
  1) web_menu ;;
  2) print_menu ;;
  0) echo "Goodbye."; exit 0 ;;
  *) echo "Invalid option. Choose 1, 2, or 0." ;;
 esac
done
