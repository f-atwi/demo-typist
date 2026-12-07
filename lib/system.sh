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

  local unit; unit=$(_unit)
  if [ ! -e "$unit" ]; then
    _mkdir_owned "$(dirname "$unit")" || die "cannot create unit dir"
    printf '[Unit]\nDescription=ydotoold\n[Service]\nExecStart=%s --socket-path=%%t/.ydotool_socket\nRestart=on-failure\n[Install]\nWantedBy=default.target\n' \
      "$(command -v ydotoold || echo /usr/bin/ydotoold)" > "$unit" || die "cannot write $unit"
    manifest_add file "$unit"
  fi

  local prof="$HOME/.profile"
  if [ ! -e "$prof" ]; then
    : > "$prof" || die "cannot create $prof"
    mkdir -p "$STATE"; manifest_add file "$prof"
  fi
  if ! grep -qxF -- "$PROFILE_LINE" "$prof"; then
    printf '%s\n' "$PROFILE_LINE" >> "$prof" || die "cannot write $prof"
    manifest_add profile-line "$PROFILE_LINE"
  fi

  systemctl --user daemon-reload || die "systemctl daemon-reload failed"
  systemctl --user enable --now ydotoold || die "cannot enable ydotoold"
  manifest_add service ydotoold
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
    if [ -f "$HOME/.profile" ]; then
      tmp=$(mktemp)
      grep -vxF -- "$x" "$HOME/.profile" > "$tmp"
      cat "$tmp" > "$HOME/.profile"; rm -f "$tmp"
    fi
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
