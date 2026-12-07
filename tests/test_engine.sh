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
fake_typist() { # orphaned process whose cmdline names typist.py, recorded in the pid file
  mkdir -p "$DEMO_TYPIST_STATE"
  ( python3 -c 'import time; time.sleep(30)' typist.py >/dev/null 2>&1 & echo $! > "$DEMO_TYPIST_STATE/typist.pid" )
}
typing_alive() { grep -q typist.py "/proc/$1/cmdline" 2>/dev/null; }
wait_for() { local _; for _ in $(seq 100); do [ -e "$1" ] && return 0; sleep 0.05; done; fail "timeout waiting for $1"; }

t_back_uses_pid_file_when_typing() {
  std; "$DEMO" next >/dev/null; "$DEMO" next >/dev/null
  fake_typist; local p; p=$(cat "$DEMO_TYPIST_STATE/typist.pid")
  touch "$DEMO_TYPIST_STATE/paused"
  out=$("$DEMO" back)
  assert_eq two "$out" reemit
  sleep 0.2; typing_alive "$p" && fail "still alive"
  assert_contains "$STUB_LOG" "ydotool key -d 20 29:1 22:1 22:0 29:0"
  assert_no_file "$DEMO_TYPIST_STATE/paused"
}
t_back_with_stale_pid_acts_as_prev() {
  std; "$DEMO" next >/dev/null; "$DEMO" next >/dev/null
  echo 999999 > "$DEMO_TYPIST_STATE/typist.pid"
  "$DEMO" back
  assert_eq 1 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
  assert_no_file "$DEMO_TYPIST_STATE/typist.pid"
}
t_back_does_not_kill_unrelated_process() {
  std; "$DEMO" next >/dev/null; "$DEMO" next >/dev/null
  sleep 30 & local p=$!
  echo "$p" > "$DEMO_TYPIST_STATE/typist.pid"
  "$DEMO" back
  local alive=1; kill -0 "$p" 2>/dev/null || alive=0
  kill "$p" 2>/dev/null
  assert_eq 1 "$alive" "unrelated process survived"
  assert_eq 1 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
  assert_no_file "$DEMO_TYPIST_STATE/typist.pid"
}
t_back_waits_for_interrupted_next_to_finish() {
  std; mkdir -p "$DEMO_TYPIST_STATE"; echo 2 > "$DEMO_TYPIST_STATE/idx"
  fake_typist; local p; p=$(cat "$DEMO_TYPIST_STATE/typist.pid")
  ( exec 9>"$DEMO_TYPIST_STATE/lock"; flock 9; : > "$TMP/held"
    while typing_alive "$p"; do sleep 0.05; done
    rm -f "$DEMO_TYPIST_STATE/typist.pid"; sleep 0.3; echo 3 > "$DEMO_TYPIST_STATE/idx" ) &
  local h=$!
  wait_for "$TMP/held"
  assert_eq "three{comment}" "$("$DEMO" back)" "reemit uses idx written by the interrupted next"
  wait "$h"
}
t_second_next_while_first_is_typing_is_ignored() {
  std; mkdir -p "$TMP/fb"
  printf '#!/usr/bin/env bash\necho x >> "%s/wl.log"; sleep 1\n' "$TMP" > "$TMP/fb/wl-copy"; chmod +x "$TMP/fb/wl-copy"
  export PATH="$TMP/fb:$PATH"
  DEMO_MODE=clip "$DEMO" next & local a=$!
  sleep 0.4
  assert_eq "" "$(DEMO_MODE=clip "$DEMO" next)" "busy press"
  wait "$a"
  assert_eq 1 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
  assert_eq 1 "$(wc -l < "$TMP/wl.log")" "emitted once"
}
t_again_ignored_while_lock_held() {
  std; "$DEMO" next >/dev/null
  ( exec 9>"$DEMO_TYPIST_STATE/lock"; flock 9; : > "$TMP/held"; exec sleep 5 ) & local h=$!
  wait_for "$TMP/held"
  out=$("$DEMO" again); kill "$h" 2>/dev/null
  assert_eq "" "$out" "busy again"
}
t_jump_rejects_invalid_numbers() {
  std; cd "$TMP"; local a
  "$DEMO" jump 2>"$TMP/err" && fail "missing arg accepted"
  assert_eq 1 "$(wc -l < "$TMP/err")" "missing arg msg"
  for a in 0 4 99 abc 1+1 -1 '' ' 2' 'a[$(touch pwned)]'; do
    "$DEMO" jump "$a" 2>"$TMP/err" && fail "accepted [$a]"
    assert_eq 1 "$(wc -l < "$TMP/err")" "one line for [$a]"
  done
  assert_no_file "$TMP/pwned"
  assert_no_file "$DEMO_TYPIST_STATE/idx"
  "$DEMO" jump 3 || fail "jump 3 rejected"
  assert_eq 2 "$(cat "$DEMO_TYPIST_STATE/idx")" idx
}
t_errors_also_notify() {
  "$DEMO" next 2>/dev/null && fail "should fail"
  assert_contains "$STUB_LOG" "notify-send"
  assert_contains "$STUB_LOG" "no active pack"
}
t_type_mode_invokes_typist() {
  mkpack "$TMP/tp" "ab"
  source "$DEMO_TYPIST_ROOT/lib/common.sh"; source "$DEMO_TYPIST_ROOT/lib/config.sh"
  config_set TYPIST_MS 1
  DEMO_MODE=type "$DEMO" next
  grep -qE '^ydotool (type|key)' "$STUB_LOG" || fail "no ydotool call: $(cat "$STUB_LOG")"
}
t_clip_mode_background_wl_copy_does_not_hold_lock() {
  std; mkdir -p "$TMP/fb"
  printf '#!/usr/bin/env bash\n( sleep 30 >/dev/null 2>&1 </dev/null & echo $! >> "%s/sleepers" )\n' "$TMP" > "$TMP/fb/wl-copy"
  chmod +x "$TMP/fb/wl-copy"; export PATH="$TMP/fb:$PATH"
  DEMO_MODE=clip "$DEMO" next; DEMO_MODE=clip "$DEMO" next
  [ -s "$TMP/sleepers" ] && kill $(cat "$TMP/sleepers") 2>/dev/null
  assert_eq 2 "$(cat "$DEMO_TYPIST_STATE/idx")" "idx advanced twice"
}
