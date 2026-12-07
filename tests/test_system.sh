LINE='export YDOTOOL_SOCKET=$XDG_RUNTIME_DIR/.ydotool_socket'
UNIT="$HOME/.config/systemd/user/ydotoold.service"
inst() { bash -c 'source "$1/lib/common.sh"; source "$1/lib/manifest.sh"; source "$1/lib/system.sh"; system_install' _ "$DEMO_TYPIST_ROOT"; }
uninst() { bash -c 'source "$1/lib/common.sh"; source "$1/lib/manifest.sh"; source "$1/lib/system.sh"; shift; system_uninstall "$@"' _ "$DEMO_TYPIST_ROOT" "$@"; }
snap() {
  ( cd "$TMP" && find home "$(basename "$DEMO_TYPIST_UDEV_RULE")" -print0 2>/dev/null | sort -z | xargs -0 -I{} sh -c 'if [ -f "$1" ]; then sha256sum "$1"; else echo "$1"; fi' _ {} )
}

t_install_records_manifest() {
  inst || fail "install failed"
  M="$DEMO_TYPIST_STATE/manifest"
  assert_contains "$M" "file	$DEMO_TYPIST_UDEV_RULE"
  assert_contains "$M" "file	$UNIT"
  assert_contains "$M" "service	ydotoold"
  assert_contains "$M" "profile-line	$LINE"
  assert_contains "$HOME/.profile" "$LINE"
  assert_contains "$STUB_LOG" "systemctl --user enable --now ydotoold"
}
t_install_twice_is_noop() {
  inst; a=$(snap); m=$(cat "$DEMO_TYPIST_STATE/manifest")
  inst; assert_eq "$a" "$(snap)" files
  assert_eq "$m" "$(cat "$DEMO_TYPIST_STATE/manifest")" manifest
}
t_uninstall_reverses_install() {
  before=$(snap); inst; uninst || fail "uninstall failed"
  assert_eq "$before" "$(snap)" tree
}
t_preexisting_rule_not_owned() {
  echo custom > "$DEMO_TYPIST_UDEV_RULE"
  inst; assert_not_contains "$DEMO_TYPIST_STATE/manifest" "$DEMO_TYPIST_UDEV_RULE"
  uninst; assert_eq custom "$(cat "$DEMO_TYPIST_UDEV_RULE")" rule
}
t_preexisting_profile_line_not_owned() {
  printf 'a\n%s\nb\n' "$LINE" > "$HOME/.profile"
  inst; assert_not_contains "$DEMO_TYPIST_STATE/manifest" "profile-line"
  uninst; assert_eq "$(printf 'a\n%s\nb\n' "$LINE")" "$(cat "$HOME/.profile")" profile
}
t_profile_rest_preserved() {
  printf 'a\nb\n' > "$HOME/.profile"
  inst; uninst; assert_eq "$(printf 'a\nb\n')" "$(cat "$HOME/.profile")" profile
}
t_uninstall_without_manifest_exits_zero() {
  out=$(uninst) || fail "nonzero"
  assert_eq "nothing to uninstall" "$out" msg
}
t_apt_removed_only_with_flag() {
  inst; uninst; assert_not_contains "$STUB_LOG" "apt-get remove"
  inst; uninst --apt; assert_contains "$STUB_LOG" "apt-get remove -y ydotool wl-clipboard libnotify-bin zenity"
}
t_apt_failure_aborts_without_recording() {
  printf '#!/bin/bash\nexit 1\n' > "$TMP/apt-get"; chmod +x "$TMP/apt-get"
  PATH="$TMP:$PATH" inst 2>/dev/null && fail "should fail"
  assert_no_file "$DEMO_TYPIST_UDEV_RULE"
  assert_no_file "$DEMO_TYPIST_STATE/manifest"
}
t_profile_without_trailing_newline_roundtrip() {
  printf 'a' > "$HOME/.profile"; sum=$(sha256sum < "$HOME/.profile")
  before=$(snap); inst
  assert_eq "$(printf 'a\n%s\n' "$LINE")" "$(cat "$HOME/.profile")" glued
  inst; assert_eq 2 "$(wc -l < "$HOME/.profile")" idempotent
  uninst
  assert_eq "$sum" "$(sha256sum < "$HOME/.profile")" bytes
  assert_eq "$before" "$(snap)" tree
}
t_preexisting_unit_not_owned() {
  mkdir -p "$(dirname "$UNIT")"; echo mine > "$UNIT"
  inst; assert_not_contains "$DEMO_TYPIST_STATE/manifest" "service"
  assert_not_contains "$DEMO_TYPIST_STATE/manifest" "$UNIT"
  uninst
  assert_eq mine "$(cat "$UNIT")" unit
  assert_not_contains "$STUB_LOG" "disable"
}
t_uninstall_calls_owned_cleanup() {
  inst; uninst
  assert_contains "$STUB_LOG" "systemctl --user disable --now ydotoold"
  assert_contains "$STUB_LOG" "sudo rm -f $DEMO_TYPIST_UDEV_RULE"
}
t_preexisting_rule_no_sudo_rm() {
  echo custom > "$DEMO_TYPIST_UDEV_RULE"; inst; uninst
  assert_not_contains "$STUB_LOG" "sudo rm"
}
