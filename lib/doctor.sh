# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"
source "$(dirname "${BASH_SOURCE[0]}")/manifest.sh"
source "$(dirname "${BASH_SOURCE[0]}")/hotkeys.sh"

DOC_FAIL=0
_d_ok() { printf 'ok %s: %s\n' "$1" "$2"; }
_d_warn() { printf 'WARN %s: %s\n' "$1" "$2"; }
_d_fail() { printf 'FAIL %s: %s\n' "$1" "$2"; DOC_FAIL=1; }

_d_gv() { # gsettings value -> plain string(s), one per line
  python3 -c '
import sys, ast
v = ast.literal_eval(sys.stdin.read().strip().replace("@as ", ""))
if isinstance(v, str): print(v)
else:
    for x in v: print(x)'
}

_doctor_hotkeys() {
  local paths="" ids id path keyname want got cmd exe packdir stop bad
  paths=$(manifest_list keybinding)
  if [ -z "$paths" ]; then _d_warn hotkeys "not installed, run democtl install"; return; fi
  packdir=$(_hk_packdir)
  stop=
  [ -n "$packdir" ] && stop=$(pack_conf_get "$packdir" stop-command)
  local list; list=$(_hk_list_get)
  for id in $HK_IDS; do
    case $id in
      pick) keyname=KEY_PICK ;; reset) keyname=KEY_RESET ;; back) keyname=KEY_BACK ;;
      pause) keyname=KEY_PAUSE ;; next) keyname=KEY_NEXT ;; again) keyname=KEY_AGAIN ;;
      stop) keyname=KEY_STOP; [ -n "$stop" ] || continue ;;
    esac
    path="$HK_BASE/demo-typist-$id/"
    bad=
    if ! grep -qxF -- "$path" <<<"$list"; then
      _d_fail hotkeys "demo-typist-$id: missing from custom-keybindings, re-run democtl install"; continue
    fi
    want=$(config_get "$keyname")
    got=$(gsettings get "$(_hk_schema "$path")" binding | _d_gv)
    if [ "$got" != "$want" ]; then
      _d_fail hotkeys "demo-typist-$id: binding is '$got', config says '$want'"; continue
    fi
    if [ "$id" != stop ]; then
      cmd=$(gsettings get "$(_hk_schema "$path")" command | _d_gv)
      exe=$(python3 -c '
import sys, shlex
for t in shlex.split(sys.argv[1]):
    if t.endswith("lib/demo.sh"): print(t); break' "$cmd")
      if [ -z "$exe" ] || [ ! -x "$exe" ]; then
        _d_fail hotkeys "demo-typist-$id: stale path, re-run democtl install"; continue
      fi
    fi
    _d_ok hotkeys "demo-typist-$id ($want)"
  done
}

_doctor_typing() {
  local chars=0123456789abcdefghijklmnopqrstuvwxyz m out="" zpid i c rest
  for m in zenity ydotool; do
    command -v "$m" >/dev/null 2>&1 || { _d_fail typing "$m not installed"; return; }
  done
  local f; f=$(mktemp) || { _d_fail typing "mktemp failed"; return; }
  _d_warn typing "keep focus on the test dialog until it closes"
  zenity --entry --title="demo-typist typing test" > "$f" 2>/dev/null &
  zpid=$!
  trap 'kill "$zpid" 2>/dev/null; rm -f "$f"; trap - INT TERM; exit 130' INT TERM
  sleep "${DEMO_TYPIST_TEST_WAIT:-1.5}"
  if ! ydotool type "$chars" >/dev/null 2>&1; then
    kill "$zpid" 2>/dev/null; wait "$zpid" 2>/dev/null
    rm -f "$f"; trap - INT TERM
    _d_fail typing "ydotool type failed"; return
  fi
  ydotool key 28:1 28:0 >/dev/null 2>&1
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    kill -0 "$zpid" 2>/dev/null || break
    sleep 0.1
  done
  kill "$zpid" 2>/dev/null
  wait "$zpid" 2>/dev/null
  out=$(cat "$f"); rm -f "$f"; trap - INT TERM
  local missing=0
  rest=$out
  for ((i = 0; i < ${#chars}; i++)); do
    c=${chars:i:1}
    if [[ "$rest" == *"$c"* ]]; then
      rest=${rest/"$c"/}
    else
      _d_fail typing "missing \"$c\""; missing=1
    fi
  done
  [ "$missing" -eq 0 ] && _d_ok typing "all 36 characters arrived"
  return 0
}

doctor_run() {
  local typing=0 a
  for a in "$@"; do
    case $a in
      --typing-test) typing=1 ;;
      *) die "doctor: unknown option: $a" ;;
    esac
  done
  DOC_FAIL=0
  local sess=${DEMO_TYPIST_SESSION:-${XDG_SESSION_TYPE:-}}
  local desk=${DEMO_TYPIST_DESKTOP:-${XDG_CURRENT_DESKTOP:-}}
  if [ "$sess" == wayland ]; then _d_ok session wayland; else _d_fail session "need Wayland, got '${sess:-unknown}'"; fi
  if [[ "$desk" == *GNOME* ]]; then _d_ok desktop "$desk"; else _d_fail desktop "need GNOME, got '${desk:-unknown}'"; fi

  local src first
  src=$(gsettings get org.gnome.desktop.input-sources sources 2>/dev/null)
  first=$(python3 -c '
import sys, ast
try:
    v = ast.literal_eval(sys.stdin.read().strip().replace("@a(ss) ", ""))
    print(v[0][0] + " " + v[0][1])
except Exception: pass' <<<"$src")
  if [ "$first" == "xkb us" ]; then _d_ok layout "us"
  else _d_warn layout "first input source is '${first:-unknown}'; typing assumes a US layout"; fi

  local sock="${XDG_RUNTIME_DIR:-}/.ydotool_socket"
  if systemctl --user is-active ydotoold >/dev/null 2>&1 && [ -e "$sock" ]; then
    _d_ok ydotoold "active, socket present"
  else
    _d_fail ydotoold "service not active or $sock missing; run democtl install"
  fi

  local ui=${DEMO_TYPIST_UINPUT:-/dev/uinput}
  if [ -w "$ui" ]; then _d_ok uinput "$ui writable"; else _d_fail uinput "$ui not writable"; fi

  local user=${USER:-$(id -un)}
  if id -nG | tr ' ' '\n' | grep -qxF input; then _d_ok input-group "$user is in input"
  else _d_fail input-group "run: sudo usermod -aG input $user  (then log out and back in)"; fi

  _doctor_hotkeys

  local pd=""
  [ -f "$CONF/pack" ] && IFS= read -r pd < "$CONF/pack"
  if [ -n "$pd" ] && [ -f "$pd/cmds.txt" ]; then _d_ok pack "$pd"
  else _d_fail pack "no active pack with cmds.txt; run democtl use <dir>"; fi

  local m
  for m in ydotool wl-copy zenity; do
    if command -v "$m" >/dev/null 2>&1; then _d_ok deps "$m"; else _d_fail deps "$m missing"; fi
  done
  if command -v notify-send >/dev/null 2>&1; then _d_ok deps notify-send; else _d_warn deps "notify-send missing"; fi

  [ "$typing" -eq 1 ] && _doctor_typing
  [ "$DOC_FAIL" -eq 0 ]
}
