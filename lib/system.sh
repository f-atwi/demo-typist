# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
APT_PKGS=(ydotool wl-clipboard libnotify-bin zenity)
PROFILE_LINE='export YDOTOOL_SOCKET=$XDG_RUNTIME_DIR/.ydotool_socket'
RULE_TEXT='KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"'

_rule() { echo "${DEMO_TYPIST_UDEV_RULE:-/etc/udev/rules.d/60-uinput.rules}"; }
_unit() { echo "$HOME/.config/systemd/user/ydotoold.service"; }

# mkdir -p that records every directory it creates (outermost first)
_mkdir_owned() {
  local d=$1 missing=() x
  while [ ! -d "$d" ]; do missing=("$d" "${missing[@]}"); d=$(dirname "$d"); done
  [ "${#missing[@]}" -eq 0 ] && return 0
  mkdir -p "${missing[-1]}" || return 1
  mkdir -p "$STATE" || return 1
  for x in "${missing[@]}"; do manifest_add file "$x"; done
}

system_install() {
  sudo apt-get install -y "${APT_PKGS[@]}" || die "apt-get install failed"

  _mkdir_owned "$STATE" || die "cannot create $STATE"
  local rule; rule=$(_rule)
  if [ ! -e "$rule" ]; then
    printf '%s\n' "$RULE_TEXT" | sudo tee "$rule" >/dev/null || die "cannot write $rule"
    manifest_add file "$rule"
  fi
  sudo modprobe uinput || die "modprobe uinput failed"
  sudo udevadm control --reload-rules || die "udevadm reload failed"
  sudo udevadm trigger /dev/uinput || die "udevadm trigger failed"

  local unit unit_created=0; unit=$(_unit)
  if [ ! -e "$unit" ]; then
    _mkdir_owned "$(dirname "$unit")" || die "cannot create unit dir"
    printf '[Unit]\nDescription=ydotoold\n[Service]\nExecStart=%s --socket-path=%%t/.ydotool_socket\nRestart=on-failure\n[Install]\nWantedBy=default.target\n' \
      "$(command -v ydotoold || echo /usr/bin/ydotoold)" > "$unit" || die "cannot write $unit"
    manifest_add file "$unit"
    unit_created=1
  fi

  local prof="$HOME/.profile"
  if [ ! -e "$prof" ]; then
    : > "$prof" || die "cannot create $prof"
    mkdir -p "$STATE"; manifest_add file "$prof"
  fi
  if ! grep -qxF -- "$PROFILE_LINE" "$prof"; then
    local rec=$PROFILE_LINE
    if [ -s "$prof" ] && [ -n "$(tail -c1 "$prof")" ]; then
      printf '\n' >> "$prof" || die "cannot write $prof"
      rec="NL:$PROFILE_LINE"
    fi
    printf '%s\n' "$PROFILE_LINE" >> "$prof" || die "cannot write $prof"
    manifest_add profile-line "$rec"
  fi

  systemctl --user daemon-reload || die "systemctl daemon-reload failed"
  systemctl --user enable --now ydotoold || die "cannot enable ydotoold"
  [ "$unit_created" -eq 1 ] && manifest_add service ydotoold
  return 0
}

# remove exactly the bytes install appended; fall back to dropping the line
_profile_unappend() {
  local rec=$1 prof="$HOME/.profile" line=$1 add tmp t2 n
  [ -f "$prof" ] || return 0
  [[ "$rec" == NL:* ]] && line=${rec#NL:}
  tmp=$(mktemp); t2=$(mktemp)
  if [[ "$rec" == NL:* ]]; then printf '\n%s\n' "$line" > "$tmp"; else printf '%s\n' "$line" > "$tmp"; fi
  n=$(stat -c %s "$tmp")
  tail -c "$n" "$prof" > "$t2"
  if cmp -s "$tmp" "$t2"; then
    truncate -s "$(( $(stat -c %s "$prof") - n ))" "$prof"
  else
    grep -vxF -- "$line" "$prof" > "$tmp"; cat "$tmp" > "$prof"
  fi
  rm -f "$tmp" "$t2"
}

system_uninstall() {
  local apt=0 x tmp
  [ "${1:-}" == "--apt" ] && apt=1
  if ! manifest_exists; then say "nothing to uninstall"; return 0; fi

  while IFS= read -r x; do
    systemctl --user disable --now "$x" || say "warning: could not disable $x"
    manifest_remove service "$x"
  done < <(manifest_list service)

  while IFS= read -r x; do
    _profile_unappend "$x"
    manifest_remove profile-line "$x"
  done < <(manifest_list profile-line)

  local files=() dirs=() rule; rule=$(_rule)
  while IFS= read -r x; do
    if [ -d "$x" ]; then dirs=("$x" "${dirs[@]}"); continue; fi
    if [ "$x" == "$rule" ]; then
      sudo rm -f "$x" || say "warning: could not remove $x"
      sudo udevadm control --reload-rules || true
    elif [ "$x" == "$HOME/.profile" ] && [ -s "$x" ]; then
      :
    else
      rm -f "$x"
    fi
    manifest_remove file "$x"
  done < <(manifest_list file)
  systemctl --user daemon-reload || true

  # directories were listed outermost first; the list was reversed above
  for x in "${dirs[@]}"; do manifest_remove file "$x"; done
  for x in "${dirs[@]}"; do rmdir "$x" 2>/dev/null || true; done

  if [ "$apt" -eq 1 ]; then
    sudo apt-get remove -y "${APT_PKGS[@]}" || say "warning: apt-get remove failed"
  fi
}
