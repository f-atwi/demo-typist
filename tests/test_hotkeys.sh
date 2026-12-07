source "$(dirname "${BASH_SOURCE[0]}")/../lib/hotkeys.sh"

MK=org.gnome.settings-daemon.plugins.media-keys
CK=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
ent() { echo "$MK.custom-keybinding:$CK/$1/"; }
mkpack() { # [stop-command]
  local d="$TMP/pack"; mkdir -p "$d"; : > "$d/pack.conf"
  [ -n "${1:-}" ] && echo "stop-command=$1" > "$d/pack.conf"
  mkdir -p "$CONF"; echo "$d" > "$CONF/pack"
}
bindings() { grep -c "	binding	" "$STUB_GSETTINGS"; }

t_register_adds_six_entries_without_stop() {
  hotkeys_register || fail "register failed"
  assert_eq 6 "$(bindings)" "bindings"
  assert_eq "'F9'" "$(gsettings get "$(ent demo-typist-next)" binding)" "next key"
  assert_eq "'demo-typist next'" "$(gsettings get "$(ent demo-typist-next)" name)" "name"
  assert_eq 6 "$(manifest_list keybinding | wc -l)" "manifest"
  hotkeys_register
  assert_eq 6 "$(manifest_list keybinding | wc -l)" "manifest idempotent"
  assert_eq 6 "$(gsettings get $MK custom-keybindings | grep -o demo-typist- | wc -l)" "list once"
}
t_stop_entry_only_when_pack_defines_it() {
  mkpack 'echo "hi there"'
  hotkeys_register || fail "register"
  assert_eq 7 "$(bindings)" "seven"
  assert_eq "'<Super>F4'" "$(gsettings get "$(ent demo-typist-stop)" binding)" "stop key"
  assert_contains <(gsettings get "$(ent demo-typist-stop)" command) "sh -c \\'cd"
  mkpack
  hotkeys_register
  assert_eq 6 "$(bindings)" "stop removed"
  assert_eq 6 "$(manifest_list keybinding | wc -l)" "manifest"
  assert_not_contains <(gsettings get $MK custom-keybindings) demo-typist-stop
}
t_users_own_shortcuts_preserved() {
  gsettings set $MK custom-keybindings "['$CK/mine/']"
  gsettings set "$(ent mine)" binding "'<Super>x'"
  hotkeys_register || fail "register"
  assert_contains <(gsettings get $MK custom-keybindings) "$CK/mine/"
  assert_eq "'<Super>x'" "$(gsettings get "$(ent mine)" binding)" "binding"
  hotkeys_unregister
  assert_eq "['$CK/mine/']" "$(gsettings get $MK custom-keybindings)" "list"
  assert_eq "'<Super>x'" "$(gsettings get "$(ent mine)" binding)" "binding after"
  assert_eq 1 "$(bindings)" "only mine"
  assert_eq 0 "$(manifest_list keybinding | wc -l)" "manifest empty"
}
t_unregister_resets_list_when_empty() {
  hotkeys_register; hotkeys_unregister
  assert_eq 0 "$(wc -l < "$STUB_GSETTINGS")" "pristine"
}
t_conflict_refused_without_force() {
  gsettings set org.gnome.desktop.wm.keybindings close "['<Alt>F4', 'F9']"
  hotkeys_register 2>"$TMP/err" && fail "should refuse"
  assert_contains "$TMP/err" "org.gnome.desktop.wm.keybindings close"
  assert_eq 0 "$(bindings)" "nothing registered"
  assert_eq 0 "$(manifest_list keybinding | wc -l)" "manifest"
}
t_force_registers_conflicting_key() {
  gsettings set org.gnome.desktop.wm.keybindings close "['F9']"
  hotkeys_register --force 2>/dev/null || fail "force"
  assert_eq 6 "$(bindings)" "bound"
}
t_user_custom_conflict_detected() {
  gsettings set $MK custom-keybindings "['$CK/mine/']"
  gsettings set "$(ent mine)" binding "'F5'"
  local out; out=$(hotkeys_conflicts F5)
  assert_contains <(echo "$out") "$CK/mine/"
  assert_contains <(echo "$out") "binding 'F5'"
  assert_eq "" "$(hotkeys_conflicts F6)" "none"
  assert_eq "" "$(hotkeys_conflicts "")" "empty accel"
  hotkeys_register 2>"$TMP/err" && fail "should refuse"
  assert_contains "$TMP/err" "$CK/mine/"
}

t_legacy_demo_entries_removed() {
  gsettings set $MK custom-keybindings "['$CK/demo-next/', '$CK/demo-hookstop/', '$CK/mine/']"
  gsettings set "$(ent demo-next)" binding "'F9'"
  hotkeys_register --force 2>/dev/null
  echo n | hotkeys_legacy_cleanup
  assert_contains <(gsettings get $MK custom-keybindings) demo-next/
  echo y | hotkeys_legacy_cleanup
  assert_not_contains <(gsettings get $MK custom-keybindings) "demo-next/"
  assert_not_contains <(gsettings get $MK custom-keybindings) demo-hookstop
  assert_contains <(gsettings get $MK custom-keybindings) "/mine/"
  assert_contains <(gsettings get $MK custom-keybindings) "demo-typist-next"
  assert_eq "" "$(gsettings get "$(ent demo-next)" binding)" "reset"
}
t_repo_path_with_spaces_in_command() {
  export DEMO_TYPIST_ROOT="$TMP/my repo's \$dir"; ROOT=$DEMO_TYPIST_ROOT
  hotkeys_register || fail "register"
  local c; c=$(gsettings get "$(ent demo-typist-next)" command)
  assert_contains <(echo "$c") "DEMO_TYPIST_ROOT=\\'$TMP/my repo"
  assert_contains <(echo "$c") "\\'/lib/demo.sh next"
}
t_config_key_change_reregisters() {
  config_set KEY_NEXT F11
  hotkeys_register || fail "register"
  assert_eq "'F11'" "$(gsettings get "$(ent demo-typist-next)" binding)" "new key"
  assert_eq 6 "$(manifest_list keybinding | wc -l)" "manifest"
}

t_duplicate_accelerators_refused_in_register() {
  config_set KEY_NEXT F10
  hotkeys_register --force 2>"$TMP/err" && fail "should refuse"
  assert_contains "$TMP/err" KEY_NEXT; assert_contains "$TMP/err" KEY_AGAIN
  assert_eq 0 "$(bindings)" "nothing registered"
}
t_legacy_prompt_lists_name_command_binding() {
  gsettings set $MK custom-keybindings "['$CK/demo-foo/']"
  gsettings set "$(ent demo-foo)" name "'demo foo'"
  gsettings set "$(ent demo-foo)" command "'/bin/foo --bar'"
  gsettings set "$(ent demo-foo)" binding "'<Super>y'"
  echo n | hotkeys_legacy_cleanup > "$TMP/out"
  assert_contains "$TMP/out" "demo foo"
  assert_contains "$TMP/out" "/bin/foo --bar"
  assert_contains "$TMP/out" "<Super>y"
  assert_contains <(gsettings get $MK custom-keybindings) demo-foo/
  echo y | hotkeys_legacy_cleanup >/dev/null
  assert_not_contains <(gsettings get $MK custom-keybindings) demo-foo
}
t_conflict_message_has_hint() {
  gsettings set org.gnome.desktop.wm.keybindings close "['F9']"
  hotkeys_register 2>"$TMP/err" && fail "should refuse"
  assert_contains "$TMP/err" "use --force to override, or --remove-legacy to remove old demo-* shortcuts"
}
