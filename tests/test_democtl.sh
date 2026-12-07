D="$DEMO_TYPIST_ROOT/democtl"
MK=org.gnome.settings-daemon.plugins.media-keys
CK=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
snap() {
  ( cd "$TMP" && find home "$(basename "$DEMO_TYPIST_UDEV_RULE")" -print0 2>/dev/null | sort -z | xargs -0 -I{} sh -c 'if [ -f "$1" ]; then sha256sum "$1"; else echo "$1"; fi' _ {} )
  cat "$STUB_GSETTINGS"
}
mkp() { mkdir -p "$1"; echo "echo hi" > "$1/cmds.txt"; }

t_install_then_uninstall_leaves_tree_unchanged() {
  mkdir -p "$HOME/.config" "$HOME/.local/state"
  before=$(snap)
  "$D" install --yes >/dev/null || fail "install"
  assert_file "$DEMO_TYPIST_STATE/manifest"
  assert_file "$DEMO_TYPIST_CONFIG/pack"
  "$D" uninstall --yes --purge >/dev/null || fail "uninstall"
  assert_eq "$before" "$(snap)" tree
}
t_use_missing_cmds_errors() {
  mkdir "$TMP/empty"
  "$D" use "$TMP/empty" 2>"$TMP/err" && fail "should fail"
  assert_contains "$TMP/err" "cmds.txt not found in $TMP/empty"
}
t_use_sets_active_pack_with_spaces() {
  mkp "$TMP/my \$pack"
  mkdir -p "$DEMO_TYPIST_STATE"; echo 2 > "$DEMO_TYPIST_STATE/idx"
  (cd "$TMP" && "$D" use "my \$pack") || fail "use"
  assert_eq "$TMP/my \$pack" "$(cat "$DEMO_TYPIST_CONFIG/pack")" pack
  assert_no_file "$DEMO_TYPIST_STATE/idx"
}
t_new_pack_creates_starter() {
  "$D" new-pack "$TMP/np" >/dev/null || fail "new-pack"
  assert_file "$TMP/np/cmds.txt"
  mkdir "$TMP/np2"; "$D" new-pack "$TMP/np2" >/dev/null || fail "empty dir ok"
  assert_file "$TMP/np2/cmds.txt"
}
t_new_pack_refuses_nonempty() {
  mkdir "$TMP/ne"; touch "$TMP/ne/x"
  "$D" new-pack "$TMP/ne" 2>/dev/null && fail "should refuse"
  assert_no_file "$TMP/ne/cmds.txt"
}
t_config_set_key_reregisters() {
  "$D" install --yes >/dev/null || fail "install"
  "$D" config KEY_NEXT F11 >/dev/null || fail "config"
  assert_eq F11 "$("$D" config KEY_NEXT)" value
  assert_eq "'F11'" "$(gsettings get "$MK.custom-keybinding:$CK/demo-typist-next/" binding)" binding
  gsettings set org.gnome.desktop.wm.keybindings close "['F12']"
  "$D" config KEY_NEXT F12 2>/dev/null && fail "conflict should fail"
  assert_eq F11 "$("$D" config KEY_NEXT)" restored
  "$D" config | grep -qx 'MODE=type' || fail "list"
}
t_status_output() {
  out=$("$D" status); echo "$out" | grep -qx 'pack: none' || fail "pack none: $out"
  echo "$out" | grep -qx 'position: n/a' || fail "pos"
  echo "$out" | grep -qx 'installed: no' || fail "inst"
  mkp "$TMP/p"; "$D" use "$TMP/p" >/dev/null
  out=$("$D" status)
  echo "$out" | grep -qx "pack: $TMP/p" || fail "pack: $out"
  echo "$out" | grep -qx 'position: 0/1' || fail "position: $out"
  echo "$out" | grep -qx 'mode: type' || fail "mode"
  echo "$out" | grep -qx 'paused: no' || fail "paused"
}
t_unknown_command_exits_nonzero() {
  "$D" bogus 2>"$TMP/err" >/dev/null && fail "should fail"
  assert_contains "$TMP/err" install
  "$D" help | grep -q uninstall || fail "help"
}
t_purge_removes_config_and_state() {
  "$D" install --yes >/dev/null
  "$D" uninstall --yes --purge >/dev/null || fail "uninstall"
  assert_no_file "$DEMO_TYPIST_CONFIG"
  assert_no_file "$DEMO_TYPIST_STATE"
}
t_plain_uninstall_keeps_config() {
  "$D" install --yes >/dev/null
  "$D" uninstall --yes >/dev/null || fail "uninstall"
  assert_file "$DEMO_TYPIST_CONFIG/config"
  assert_no_file "$DEMO_TYPIST_UDEV_RULE"
  assert_eq 0 "$(grep -c demo-typist "$STUB_GSETTINGS")" gsettings
}
t_uninstall_without_manifest_exits_zero() {
  out=$("$D" uninstall --yes) || fail "nonzero"
  assert_eq "nothing to uninstall" "$out" msg
}
t_install_aborts_on_conflict_without_force() {
  gsettings set org.gnome.desktop.wm.keybindings close "['F9']"
  "$D" install --yes >/dev/null 2>"$TMP/err" && fail "should fail"
  assert_contains "$TMP/err" "--force"
  assert_file "$DEMO_TYPIST_STATE/manifest"
  "$D" install --yes --force >/dev/null 2>&1 || fail "force"
}
t_user_shortcut_survives() {
  gsettings set $MK custom-keybindings "['$CK/mine/']"
  gsettings set "$MK.custom-keybinding:$CK/mine/" binding "'<Super>x'"
  "$D" install --yes >/dev/null || fail install
  "$D" uninstall --yes >/dev/null || fail uninstall
  assert_eq "['$CK/mine/']" "$(gsettings get $MK custom-keybindings)" list
  assert_eq "'<Super>x'" "$(gsettings get "$MK.custom-keybinding:$CK/mine/" binding)" binding
}
t_runs_via_symlink() {
  ln -s "$D" "$TMP/link"
  (cd / && env -u DEMO_TYPIST_ROOT "$TMP/link" status) | grep -q 'mode:' || fail "symlink"
}
t_purge_never_removes_parents() {
  mkdir -p "$HOME/.config" "$HOME/.local/state"
  "$D" install --yes >/dev/null || fail install
  "$D" uninstall --yes --purge >/dev/null || fail uninstall
  assert_file "$HOME/.config"; assert_file "$HOME/.local/state"; assert_file "$HOME"
  export DEMO_TYPIST_CONFIG="$TMP/c1/c2/conf" DEMO_TYPIST_STATE="$TMP/s1/s2/state"
  mkdir -p "$TMP/c1/c2" "$TMP/s1/s2"
  "$D" install --yes >/dev/null || fail install2
  "$D" uninstall --yes --purge >/dev/null || fail uninstall2
  assert_no_file "$DEMO_TYPIST_CONFIG"; assert_no_file "$DEMO_TYPIST_STATE"
  assert_file "$TMP/c1/c2"; assert_file "$TMP/s1/s2"
}
t_install_declines_on_eof() {
  "$D" install </dev/null >/dev/null 2>&1 && fail "should fail"
  assert_no_file "$DEMO_TYPIST_STATE/manifest"
  [ ! -s "$STUB_LOG" ] || fail "system changes made"
}

seed_legacy() { # binding
  gsettings set $MK custom-keybindings "['$CK/demo-foo/']"
  gsettings set "$MK.custom-keybinding:$CK/demo-foo/" name "'demo foo'"
  gsettings set "$MK.custom-keybinding:$CK/demo-foo/" command "'/bin/foo'"
  gsettings set "$MK.custom-keybinding:$CK/demo-foo/" binding "'$1'"
}
t_install_yes_skips_legacy_cleanup() {
  seed_legacy "<Super>y"
  out=$("$D" install --yes 2>&1) || fail "install: $out"
  assert_contains <(echo "$out") "skipped removal of 1 old demo-* shortcuts; use --remove-legacy"
  assert_contains <(gsettings get $MK custom-keybindings) demo-foo/
  assert_eq "'<Super>y'" "$(gsettings get "$MK.custom-keybinding:$CK/demo-foo/" binding)" binding
}
t_install_yes_with_conflicting_legacy_refuses_and_hints() {
  seed_legacy F9
  "$D" install --yes >/dev/null 2>"$TMP/err" && fail "should refuse"
  assert_contains "$TMP/err" "--remove-legacy"
  assert_contains <(gsettings get $MK custom-keybindings) demo-foo/
}
t_install_yes_remove_legacy_removes() {
  seed_legacy F9
  "$D" install --yes --remove-legacy >/dev/null 2>&1 || fail "install"
  assert_not_contains <(gsettings get $MK custom-keybindings) demo-foo
}
t_install_interactive_prompts_with_details() {
  seed_legacy "<Super>y"
  printf 'y\nn\n' | "$D" install > "$TMP/out" 2>&1 || fail "install"
  assert_contains "$TMP/out" "demo foo"; assert_contains "$TMP/out" "/bin/foo"; assert_contains "$TMP/out" "<Super>y"
  assert_contains <(gsettings get $MK custom-keybindings) demo-foo/
}
t_config_rejects_invalid_values() {
  "$D" install --yes >/dev/null || fail install
  local before; before=$(cat "$DEMO_TYPIST_CONFIG/config")
  "$D" config MODE bogus 2>"$TMP/err" && fail "MODE"
  "$D" config TYPIST_MS 0 2>/dev/null && fail "MS"
  "$D" config NOTIFY 7 2>/dev/null && fail "NOTIFY"
  "$D" config KEY_NEXT "" 2>/dev/null && fail "empty key"
  "$D" config KEY_NEXT F10 2>"$TMP/err" && fail "dup"
  assert_contains "$TMP/err" KEY_AGAIN
  assert_eq "$before" "$(cat "$DEMO_TYPIST_CONFIG/config")" untouched
}
t_uninstall_prompt_lists_what_it_removes() {
  "$D" install --yes >/dev/null || fail install
  printf 'n\n' | "$D" uninstall --purge > "$TMP/out" 2>&1 && fail "should abort"
  assert_contains "$TMP/out" "keybinding"
  assert_contains "$TMP/out" "$DEMO_TYPIST_UDEV_RULE"
  assert_contains "$TMP/out" "rm -rf $DEMO_TYPIST_CONFIG"
  assert_contains "$TMP/out" "$DEMO_TYPIST_STATE"
  assert_file "$DEMO_TYPIST_STATE/manifest"
}
t_purge_refuses_dangerous_dirs() {
  mkdir -p "$TMP/safe"
  DEMO_TYPIST_CONFIG="$HOME" DEMO_TYPIST_STATE="$TMP/safe" "$D" uninstall --yes --purge 2>/dev/null && fail "HOME conf"
  DEMO_TYPIST_CONFIG="$TMP/safe" DEMO_TYPIST_STATE="/" "$D" uninstall --yes --purge 2>/dev/null && fail "root state"
  DEMO_TYPIST_CONFIG="$TMP/safe" DEMO_TYPIST_STATE="$HOME/" "$D" uninstall --yes --purge 2>/dev/null && fail "HOME/ state"
  assert_file "$HOME/.keep"; assert_file "$TMP/safe"
}
