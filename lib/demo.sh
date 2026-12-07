#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
# Usage: demo.sh [next|prev|back|again|reset|show|jump N|pick|toggle]   (default: next)
SELF=$(readlink -f "${BASH_SOURCE[0]}")
LIBDIR=$(dirname "$SELF")
source "$LIBDIR/common.sh"
source "$LIBDIR/config.sh"
IDX=$STATE/idx

# errors from hotkey launches are invisible on stderr, so also show them as a notification
die() {
  echo "$*" >&2
  command -v notify-send >/dev/null && notify-send -e "demo-typist" "$*" 2>/dev/null 9>&-
  exit 1
}
mkdir -p "$STATE" || die "cannot create $STATE"

# a press while a command is still typing is ignored
case ${1:-next} in
  next|again) exec 9>"$STATE/lock"; flock -n 9 || exit 0 ;;
esac

mode=$(config_get MODE)
L=(); i=0
if [ "${1:-next}" != toggle ]; then
  [ -f "$CONF/pack" ] || die "no active pack: run democtl use <dir>"
  IFS= read -r PACK < "$CONF/pack"
  [ -f "$PACK/cmds.txt" ] || die "cmds.txt not found in $PACK"
  mapfile -t L < <(grep -vE '^\s*(#|$)' "$PACK/cmds.txt")
  [ "${#L[@]}" -gt 0 ] || die "no commands in $PACK/cmds.txt"
  i=$(cat "$IDX" 2>/dev/null || echo 0)
  [[ $i =~ ^[0-9]+$ ]] || i=0
fi

emit() {
  local s=$1
  case $s in '@skip '*) s="${s#@skip }{comment}" ;; esac
  case $mode in
    type)  sleep 0.4
           DEMO_TYPIST_STATE="$STATE" TYPIST_MS="$(config_get TYPIST_MS)" python3 "$LIBDIR/typist.py" "$s" 9>&- ;;
    clip)  printf %s "$s" | wl-copy 9>&- ;;
    print) echo "$s" ;;
  esac
}

# one notification slot: a new message replaces the previous one, and it is transient
notify() {
  [ "$(config_get NOTIFY)" == 1 ] || return 0
  command -v notify-send >/dev/null || return 0
  local t=$1; shift
  local id; id=$(cat "$STATE/.nid" 2>/dev/null)
  id=$(notify-send -p -e ${id:+-r "$id"} -t "$t" "$@" 2>/dev/null 9>&-) && echo "$id" > "$STATE/.nid"
  return 0
}
note() { notify 2500 "demo $i/${#L[@]}" "next: ${L[$i]:-<done>}"; }

case ${1:-next} in
  toggle) if [ -e "$STATE/paused" ]; then rm "$STATE/paused"; notify 1200 "demo" "resumed"
          else touch "$STATE/paused"; notify 1200 "demo" "paused"; fi; exit 0 ;;
  next)  rm -f "$STATE/paused"
         [ "$i" -ge "${#L[@]}" ] && { notify 2500 "demo" "queue finished"; echo done; exit 0; }
         emit "${L[$i]}"; echo $((i+1)) > "$IDX"; i=$((i+1)); note ;;
  again) rm -f "$STATE/paused"; [ "$i" -gt 0 ] && emit "${L[$((i-1))]}" ;;
  prev)  [ "$i" -gt 0 ] && { echo $((i-1)) > "$IDX"; i=$((i-1)); note; } ;;
  back)  pid=$(cat "$STATE/typist.pid" 2>/dev/null)
         if [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null \
            && [[ $(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null) == *typist.py* ]]; then
           kill -TERM "$pid" 2>/dev/null
           for _ in $(seq 20); do [ -e "$STATE/typist.pid" ] || break; sleep 0.05; done
           exec 9>"$STATE/lock"; flock -w 2 9 || die "back: previous command is still running"
           i=$(cat "$IDX" 2>/dev/null || echo 0)
           [[ $i =~ ^[0-9]+$ ]] || i=0
           rm -f "$STATE/paused"; ydotool key -d 20 29:1 22:1 22:0 29:0 9>&-  # Ctrl+U
           [ "$i" -gt 0 ] && emit "${L[$((i-1))]}"
         else rm -f "$STATE/typist.pid"; "$SELF" prev; fi ;;
  pick)  rows=(); for n in "${!L[@]}"; do rows+=("$((n+1))" "$([ "$n" -eq "$i" ] && echo '▶ next' || ([ "$n" -lt "$i" ] && echo '✓'))" "${L[$n]}"); done
         n=$(zenity --list --title="demo: jump to statement (now at $i/${#L[@]})" --width=1000 --height=600 \
               --column="#" --column="" --column="statement" --print-column=1 "${rows[@]}" 2>/dev/null 9>&-)
         if [[ $n =~ ^[0-9]+$ ]]; then echo $((n-1)) > "$IDX"; i=$((n-1)); note; fi ;;
  reset) echo 0 > "$IDX"; i=0; note ;;
  jump)  [[ ${2:-} =~ ^[0-9]{1,6}$ ]] && [ "$((10#$2))" -ge 1 ] && [ "$((10#$2))" -le "${#L[@]}" ] \
           || die "jump: N must be a number from 1 to ${#L[@]}"
         n=$((10#$2)); echo $((n-1)) > "$IDX"; i=$((n-1)); note ;;
  show)  for n in "${!L[@]}"; do printf '%s %2d  %s\n' "$([ "$n" -eq "$i" ] && echo '>' || echo ' ')" $((n+1)) "${L[$n]}"; done ;;
esac
