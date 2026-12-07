source "$(dirname "${BASH_SOURCE[0]}")/../lib/doctor.sh"

D="$DEMO_TYPIST_ROOT/democtl"
FB="$TMP/fakebin"

mkfake() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$FB/$1"; chmod +x "$FB/$1"; }
healthy() {
  mkdir -p "$FB"; export PATH="$FB:$PATH"
  mkfake wl-copy 'exit 0'
  mkfake zenity 'echo "${ZEN_OUT:-0123456789abcdefghijklmnopqrstuvwxyz}"'
  mkfake id 'case "$1" in -nG) echo "users input";; -un) echo tester;; *) exec /usr/bin/id "$@";; esac'
  export DEMO_TYPIST_SESSION=wayland DEMO_TYPIST_DESKTOP=ubuntu:GNOME
  export DEMO_TYPIST_UINPUT="$TMP/uinput" DEMO_TYPIST_TEST_WAIT=0.1
  : > "$TMP/uinput"; : > "$XDG_RUNTIME_DIR/.ydotool_socket"
  gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'us')]"
  mkdir -p "$TMP/p"; echo "echo hi" > "$TMP/p/cmds.txt"
  "$D" install --yes >/dev/null || fail "install"
  "$D" use "$TMP/p" >/dev/null || fail "use"
}
run() { "$D" doctor "$@" > "$TMP/out" 2>&1; }

t_all_ok_in_healthy_fake_env() {
  healthy
  run || { cat "$TMP/out" >&2; fail "doctor failed"; }
  assert_not_contains "$TMP/out" FAIL
  assert_not_contains "$TMP/out" WARN
  assert_eq 6 "$(grep -c '^ok hotkeys' "$TMP/out")" "hotkey lines"
  assert_contains "$TMP/out" "ok session"
  assert_contains "$TMP/out" "ok pack"
}
t_not_in_input_group_prints_usermod_command() {
  healthy
  export USER=tester
  mkfake id 'case "$1" in -nG) echo users;; -un) echo tester;; *) exec /usr/bin/id "$@";; esac'
  run && fail "should exit 1"
  assert_contains "$TMP/out" "FAIL input-group"
  assert_contains "$TMP/out" "sudo usermod -aG input tester"
  assert_contains "$TMP/out" "log out"
  assert_not_contains "$STUB_LOG" usermod
}
t_stale_hotkey_path_flagged() {
  healthy
  CK=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
  gsettings set "org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$CK/demo-typist-next/" command "'/nonexistent/lib/demo.sh next'"
  run && fail "should exit 1"
  assert_contains "$TMP/out" "FAIL hotkeys: demo-typist-next"
  assert_contains "$TMP/out" "stale path, re-run democtl install"
}
t_hotkey_binding_mismatch_flagged() {
  healthy
  config_set KEY_NEXT F11
  run && fail "should exit 1"
  assert_contains "$TMP/out" "FAIL hotkeys: demo-typist-next"
}
t_not_installed_warns_hotkeys() {
  healthy
  "$D" uninstall --yes >/dev/null
  run
  assert_contains "$TMP/out" "WARN hotkeys: not installed, run democtl install"
}
t_non_us_layout_warns() {
  healthy
  gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'fr')]"
  run || fail "warn must not fail"
  assert_contains "$TMP/out" "WARN layout"
}
t_x11_session_fails() {
  healthy
  export DEMO_TYPIST_SESSION=x11
  run && fail "should exit 1"
  assert_contains "$TMP/out" "FAIL session"
}
t_typing_test_reports_missing_char() {
  healthy
  ZEN_OUT=023456789abcdefghijklmnopqrstuvwxyz run --typing-test && fail "should exit 1"
  assert_contains "$TMP/out" 'FAIL typing: missing "1"'
}
t_typing_test_ok_when_all_arrive() {
  healthy
  run --typing-test || { cat "$TMP/out" >&2; fail "failed"; }
  assert_contains "$TMP/out" "ok typing: all 36 characters arrived"
  assert_contains "$STUB_LOG" "ydotool key 28:1 28:0"
}

t_stop_hotkey_line_only_with_stop_command() {
  healthy
  run || fail "doctor"
  assert_not_contains "$TMP/out" "demo-typist-stop"
  echo 'stop-command=echo bye' > "$TMP/p/pack.conf"
  "$D" use "$TMP/p" >/dev/null || fail use
  run || { cat "$TMP/out" >&2; fail "doctor with stop"; }
  assert_eq 7 "$(grep -c '^ok hotkeys' "$TMP/out")" "hotkey lines"
  assert_contains "$TMP/out" "ok hotkeys: demo-typist-stop"
}
t_typing_test_sends_expected_text_and_warns() {
  healthy
  run --typing-test || fail "failed"
  assert_contains "$STUB_LOG" "ydotool type 0123456789abcdefghijklmnopqrstuvwxyz"
  assert_contains "$TMP/out" "keep focus"
}
t_typing_test_reports_ydotool_type_failure() {
  healthy
  mkfake ydotool 'case "$1" in type) exit 1;; esac'
  run --typing-test && fail "should exit 1"
  assert_contains "$TMP/out" "FAIL typing: ydotool type failed"
  assert_not_contains "$TMP/out" "missing"
}
t_typing_test_cleans_up_on_sigterm() {
  healthy
  mkdir -p "$TMP/tmpd"; export TMPDIR="$TMP/tmpd" DEMO_TYPIST_TEST_WAIT=3
  mkfake zenity 'echo $$ > "'"$TMP"'/zpid"; exec sleep 30'
  "$D" doctor --typing-test >/dev/null 2>&1 & local d=$!
  wait_zpid() { local _; for _ in $(seq 100); do [ -s "$TMP/zpid" ] && return 0; sleep 0.05; done; return 1; }
  wait_zpid || fail "zenity never started"
  kill -TERM "$d"; wait "$d" 2>/dev/null
  sleep 0.3
  kill -0 "$(cat "$TMP/zpid")" 2>/dev/null && { kill "$(cat "$TMP/zpid")"; fail "zenity left running"; }
  assert_eq "" "$(ls -A "$TMP/tmpd")" "temp file left"
}
