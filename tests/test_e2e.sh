D="$DEMO_TYPIST_ROOT/democtl"
snap() {
  ( cd "$TMP" && p=(home); [ -e "$DEMO_TYPIST_UDEV_RULE" ] && p+=("$(basename "$DEMO_TYPIST_UDEV_RULE")")
    find "${p[@]}" -print0 | sort -z | xargs -0 -I{} sh -c 'if [ -f "$1" ]; then sha256sum "$1"; else echo "$1"; fi' _ {} )
  sort "$STUB_GSETTINGS"
}

t_e2e_install_use_run_uninstall() {
  local h
  for h in "What it is" Requirements Install "Make your own pack" Hotkeys Configuration Modify Revert Troubleshooting "Security note"; do
    grep -qE "^#+ $h\$" "$DEMO_TYPIST_ROOT/README.md" || fail "README lacks heading: $h"
  done
  mkdir -p "$HOME/.config" "$HOME/.local/state"
  local MK=org.gnome.settings-daemon.plugins.media-keys
  local CK=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
  gsettings set $MK custom-keybindings "['$CK/demo-foo/']"
  gsettings set "$MK.custom-keybinding:$CK/demo-foo/" binding "'<Super>y'"
  before=$(snap)
  out=$("$D" install --yes) || fail "install"
  assert_contains <(echo "$out") "skipped removal of 1 old demo-* shortcuts"
  assert_contains <(gsettings get $MK custom-keybindings) demo-foo/
  "$D" new-pack "$TMP/my pack" >/dev/null || fail "new-pack"
  printf 'echo one\nls -la\n' > "$TMP/my pack/cmds.txt"
  "$D" use "$TMP/my pack" >/dev/null || fail "use"
  assert_eq "echo one" "$(DEMO_MODE=print "$DEMO_TYPIST_ROOT/lib/demo.sh" next)" first
  assert_eq "ls -la" "$(DEMO_MODE=print "$DEMO_TYPIST_ROOT/lib/demo.sh" next)" second
  assert_eq "done" "$(DEMO_MODE=print "$DEMO_TYPIST_ROOT/lib/demo.sh" next)" third
  "$DEMO_TYPIST_ROOT/lib/demo.sh" jump 3 2>/dev/null && fail "jump out of range"
  "$D" config MODE bogus 2>/dev/null && fail "config validation"
  "$D" status | grep -qx 'position: 2/2' || fail "position"
  "$D" uninstall --yes --purge >/dev/null || fail "uninstall"
  assert_eq "$before" "$(snap)" tree
}
