DEMO="$DEMO_TYPIST_ROOT/lib/demo.sh"
export DEMO_MODE=print

mkpack() { # dir [lines...]
  local d=$1; shift
  mkdir -p "$d" "$DEMO_TYPIST_CONFIG"
  printf '%s\n' "$@" > "$d/cmds.txt"
  printf '%s\n' "$d" > "$DEMO_TYPIST_CONFIG/pack"
}
std() { mkpack "$TMP/pack" "# c" "one" "" "two" "@skip three"; }

t_next_advances_and_prints() {
  std
  assert_eq one "$("$DEMO" next)" first
  assert_eq two "$("$DEMO" next)" second
  assert_eq 2 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
  assert_eq "three{comment}" "$("$DEMO")" skip
}
t_prev_goes_back() {
  std; "$DEMO" next >/dev/null; "$DEMO" next >/dev/null; "$DEMO" prev
  assert_eq 1 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
}
t_reset_returns_to_first() {
  std; "$DEMO" next >/dev/null; "$DEMO" reset
  assert_eq 0 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
}
t_jump_is_one_based_and_matches_show() {
  std; "$DEMO" jump 2
  assert_eq 1 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
  "$DEMO" show | grep -q '^>  2  two' || fail "show: $("$DEMO" show)"
}
t_show_marks_next_with_arrow() {
  std
  "$DEMO" show | head -1 | grep -q '^>  1  one' || fail "arrow"
}
t_pack_path_with_spaces() {
  mkpack "$TMP/my \$pack dir" "alpha"
  assert_eq alpha "$("$DEMO" next)" out
}
t_missing_cmds_txt_is_clear_error() {
  mkdir -p "$TMP/empty" "$DEMO_TYPIST_CONFIG"; echo "$TMP/empty" > "$DEMO_TYPIST_CONFIG/pack"
  err=$("$DEMO" next 2>&1) && fail "should fail"
  assert_eq "cmds.txt not found in $TMP/empty" "$err" msg
}
t_no_pack_is_clear_error() {
  err=$("$DEMO" next 2>&1) && fail "should fail"
  assert_eq "no active pack: run democtl use <dir>" "$err" msg
}
t_empty_cmds_txt_is_clear_error() {
  mkpack "$TMP/p2" "# only" ""
  err=$("$DEMO" next 2>&1) && fail "should fail"
  assert_eq "no commands in $TMP/p2/cmds.txt" "$err" msg
}
t_next_past_end_prints_done() {
  mkpack "$TMP/p3" "x"; "$DEMO" next >/dev/null
  assert_eq done "$("$DEMO" next)" done
}
t_toggle_creates_and_removes_paused_flag() {
  "$DEMO" toggle; assert_file "$DEMO_TYPIST_STATE/paused"
  "$DEMO" toggle; assert_no_file "$DEMO_TYPIST_STATE/paused"
}
t_back_uses_pid_file_when_typing() {
  std; "$DEMO" next >/dev/null; "$DEMO" next >/dev/null
  sleep 30 & local p=$!
  echo "$p" > "$DEMO_TYPIST_STATE/typist.pid"
  touch "$DEMO_TYPIST_STATE/paused"
  out=$("$DEMO" back)
  assert_eq two "$out" reemit
  wait "$p" 2>/dev/null; kill -0 "$p" 2>/dev/null && fail "still alive"
  assert_contains "$STUB_LOG" "ydotool key -d 20 29:1 22:1 22:0 29:0"
  assert_no_file "$DEMO_TYPIST_STATE/paused"
}
t_back_with_stale_pid_acts_as_prev() {
  std; "$DEMO" next >/dev/null; "$DEMO" next >/dev/null
  echo 999999 > "$DEMO_TYPIST_STATE/typist.pid"
  "$DEMO" back
  assert_eq 1 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
}
t_type_mode_invokes_typist() {
  mkpack "$TMP/tp" "ab"
  source "$DEMO_TYPIST_ROOT/lib/common.sh"; source "$DEMO_TYPIST_ROOT/lib/config.sh"
  config_set TYPIST_MS 1
  DEMO_MODE=type "$DEMO" next
  grep -qE '^ydotool (type|key)' "$STUB_LOG" || fail "no ydotool call: $(cat "$STUB_LOG")"
}
