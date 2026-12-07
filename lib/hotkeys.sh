# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"
source "$(dirname "${BASH_SOURCE[0]}")/manifest.sh"

HK_MK=org.gnome.settings-daemon.plugins.media-keys
HK_BASE=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
HK_IDS="pick reset back pause next again stop"

_hk_sq() { local q="'\\''"; printf "'%s'" "${1//\'/$q}"; }
_hk_gv() { local v=${1//\\/\\\\}; printf "'%s'" "${v//\'/\\\'}"; }
_hk_schema() { printf '%s.custom-keybinding:%s' "$HK_MK" "$1"; }

pack_conf_get() {
  local f="$1/pack.conf" line
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    [[ "$line" == \#* ]] && continue
    if [[ "$line" == "$2="* ]]; then printf '%s\n' "${line#*=}"; return 0; fi
  done < "$f"
}

_hk_packdir() { [ -f "$CONF/pack" ] && head -n1 "$CONF/pack"; return 0; }

_hk_list_get() {
  gsettings get "$HK_MK" custom-keybindings | python3 -c '
import sys, ast
for p in ast.literal_eval(sys.stdin.read().strip().replace("@as ", "")): print(p)'
}

_hk_list_set() { # paths on stdin
  local out
  out=$(python3 -c '
import sys
ps = [l.rstrip("\n") for l in sys.stdin if l.strip()]
print("[" + ", ".join("\x27" + p + "\x27" for p in ps) + "]" if ps else "")')
  if [ -z "$out" ]; then gsettings reset "$HK_MK" custom-keybindings
  else gsettings set "$HK_MK" custom-keybindings "$out"; fi
}

_hk_reset_entry() {
  local s a; s=$(_hk_schema "$1")
  for a in name command binding; do gsettings reset "$s" "$a"; done
}

hotkeys_conflicts() {
  local accel=$1 schema key value path
  [ -n "$accel" ] || return 0
  for schema in org.gnome.desktop.wm.keybindings org.gnome.shell.keybindings "$HK_MK"; do
    gsettings list-recursively "$schema" | while IFS=' ' read -r schema key value; do
      case $value in
        *"'$accel'"*) printf '%s %s %s\n' "$schema" "$key" "$value" ;;
      esac
    done
  done
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    [[ "$path" == */demo-typist-* ]] && continue
    gsettings list-recursively "$(_hk_schema "$path")" | while IFS=' ' read -r schema key value; do
      [ "$key" == binding ] || continue
      case $value in
        *"'$accel'"*) printf '%s %s %s %s\n' "$path" "$schema" "$key" "$value" ;;
      esac
    done
  done < <(_hk_list_get)
}

hotkeys_register() {
  local force=0 id cmd keyname accel path packdir stop uid
  [ "${1:-}" == --force ] && force=1
  uid=$(id -u)
  packdir=$(_hk_packdir)
  stop=
  [ -n "$packdir" ] && stop=$(pack_conf_get "$packdir" stop-command)

  local ids=() cmds=() accels=() keynames=() i j
  for id in $HK_IDS; do
    case $id in
      pick) cmd=pick; keyname=KEY_PICK ;;
      reset) cmd=reset; keyname=KEY_RESET ;;
      back) cmd=back; keyname=KEY_BACK ;;
      pause) cmd=toggle; keyname=KEY_PAUSE ;;
      next) cmd=next; keyname=KEY_NEXT ;;
      again) cmd=again; keyname=KEY_AGAIN ;;
      stop) keyname=KEY_STOP
        [ -n "$stop" ] || continue
        cmd="sh -c 'cd \"\$1\" && sh -c \"\$2\"' _ $(_hk_sq "$packdir") $(_hk_sq "$stop")" ;;
    esac
    if [ "$id" != stop ]; then
      cmd="env YDOTOOL_SOCKET=/run/user/$uid/.ydotool_socket DEMO_TYPIST_ROOT=$(_hk_sq "$ROOT") $(_hk_sq "$ROOT")/lib/demo.sh $cmd"
    fi
    ids+=("$id"); cmds+=("$cmd"); accels+=("$(config_get "$keyname")"); keynames+=("$keyname")
  done
  for i in "${!ids[@]}"; do
    for ((j = i + 1; j < ${#ids[@]}; j++)); do
      [ "${accels[$i]}" == "${accels[$j]}" ] || continue
      echo "${keynames[$i]} and ${keynames[$j]} are both '${accels[$i]}'; give them different keys" >&2
      return 1
    done
  done

  local conflicts="" c
  for i in "${!ids[@]}"; do
    c=$(hotkeys_conflicts "${accels[$i]}")
    [ -n "$c" ] && conflicts+="$c"$'\n'
  done
  if [ -n "$conflicts" ] && [ "$force" -eq 0 ]; then
    { echo "Key conflicts (use --force to override, or --remove-legacy to remove old demo-* shortcuts):"; printf '%s' "$conflicts"; } >&2
    return 1
  fi

  local list; list=$(_hk_list_get)
  for i in "${!ids[@]}"; do
    path="$HK_BASE/demo-typist-${ids[$i]}/"
    local s; s=$(_hk_schema "$path")
    gsettings set "$s" name "$(_hk_gv "demo-typist ${ids[$i]}")"
    gsettings set "$s" command "$(_hk_gv "${cmds[$i]}")"
    gsettings set "$s" binding "$(_hk_gv "${accels[$i]}")"
    grep -qxF -- "$path" <<<"$list" || list+=$'\n'"$path"
    manifest_add keybinding "$path"
  done
  if [ -z "$stop" ]; then
    path="$HK_BASE/demo-typist-stop/"
    if manifest_has keybinding "$path" || grep -qxF -- "$path" <<<"$list"; then
      list=$(grep -vxF -- "$path" <<<"$list") || true
      _hk_reset_entry "$path"
      manifest_remove keybinding "$path"
    fi
  fi
  _hk_list_set <<<"$list"
}

hotkeys_unregister() {
  local path list
  list=$(_hk_list_get)
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    list=$(grep -vxF -- "$path" <<<"$list") || true
    _hk_reset_entry "$path"
    manifest_remove keybinding "$path"
  done < <(manifest_list keybinding)
  _hk_list_set <<<"$list"
}

_hk_str() { gsettings get "$(_hk_schema "$1")" "$2" | python3 -c '
import sys, ast
try: print(ast.literal_eval(sys.stdin.read().strip()))
except Exception: print("")'; }

hotkeys_legacy_list() {
  local path id
  while IFS= read -r path; do
    id=$(basename "$path")
    [[ "$id" =~ ^demo-[A-Za-z0-9_]+$ ]] && printf '%s\n' "$path"
  done < <(_hk_list_get)
  return 0
}

hotkeys_legacy_cleanup() {
  local yes=0 path found=() list ans
  [ "${1:-}" == --yes ] && yes=1
  list=$(_hk_list_get)
  mapfile -t found < <(hotkeys_legacy_list)
  [ "${#found[@]}" -gt 0 ] || return 0
  if [ "$yes" -eq 0 ]; then
    echo "Old demo-* shortcuts:"
    for path in "${found[@]}"; do
      printf '  name: %s | command: %s | binding: %s\n' \
        "$(_hk_str "$path" name)" "$(_hk_str "$path" command)" "$(_hk_str "$path" binding)"
    done
    printf 'Remove %d old demo-* shortcuts? [y/N] ' "${#found[@]}"
    read -r ans || ans=
    [[ "$ans" == [yY]* ]] || return 0
  fi
  for path in "${found[@]}"; do
    list=$(grep -vxF -- "$path" <<<"$list") || true
    _hk_reset_entry "$path"
  done
  _hk_list_set <<<"$list"
}
