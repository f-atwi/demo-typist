source "$(dirname "${BASH_SOURCE[0]}")/../lib/config.sh"

t_defaults_on_init() {
  config_init
  assert_file "$CONF/config"
  assert_eq "type" "$(config_get MODE)" MODE
  assert_eq "85" "$(config_get TYPIST_MS)" TYPIST_MS
  assert_eq "<Super>F4" "$(config_get KEY_STOP)" KEY_STOP
}
t_set_then_get() {
  config_init
  config_set TYPIST_MS 40
  config_set TYPIST_MS 50
  assert_eq "50" "$(config_get TYPIST_MS)" set
  assert_eq "1" "$(grep -c '^TYPIST_MS=' "$CONF/config")" "one line"
}
t_demo_mode_env_overrides() {
  config_init
  assert_eq "clip" "$(DEMO_MODE=clip config_get MODE)" override
}
t_unknown_name_rejected() {
  config_init
  ( config_set BOGUS 1 ) 2>/dev/null && fail "accepted BOGUS"
  return 0
}
t_value_roundtrips_literally() {
  local v='a b "c" $(touch pwned); x'
  config_init
  config_set KEY_PICK "$v"
  cd "$TMP"
  assert_eq "$v" "$(config_get KEY_PICK)" roundtrip
  assert_no_file "$TMP/pwned"
  config_set KEY_BACK "it's"
  assert_eq "it's" "$(config_get KEY_BACK)" quote
}

rejects() { # name value
  local before; before=$(cat "$CONF/config")
  ( config_set "$1" "$2" ) 2>"$TMP/err" && fail "accepted $1=[$2]"
  assert_eq 1 "$(wc -l < "$TMP/err")" "one-line error for $1=[$2]"
  assert_eq "$before" "$(cat "$CONF/config")" "config untouched for $1=[$2]"
}
t_mode_validated() {
  config_init
  rejects MODE bogus; rejects MODE ""
  config_set MODE clip; config_set MODE print; config_set MODE type
}
t_typist_ms_validated() {
  config_init
  local v
  for v in 0 0.0 -5 abc 1e3 "" 1. .5 "5 "; do rejects TYPIST_MS "$v"; done
  config_set TYPIST_MS 0.5; config_set TYPIST_MS 40
  assert_eq 40 "$(config_get TYPIST_MS)" ok
}
t_notify_validated() {
  config_init
  rejects NOTIFY 2; rejects NOTIFY yes; rejects NOTIFY ""
  config_set NOTIFY 0; config_set NOTIFY 1
}
t_key_must_be_nonempty() {
  config_init
  rejects KEY_NEXT ""
}
t_newlines_rejected() {
  config_init
  rejects KEY_PICK $'F5\nMODE=print'
  rejects KEY_PICK $'F5\rx'
  rejects MODE $'type\n'
}
t_duplicate_keys_rejected() {
  config_init
  ( config_check_unique KEY_NEXT F10 ) 2>"$TMP/err" && fail "dup accepted"
  assert_eq 1 "$(wc -l < "$TMP/err")" "one line"
  assert_contains "$TMP/err" KEY_NEXT; assert_contains "$TMP/err" KEY_AGAIN
  config_check_unique KEY_NEXT F9 || fail "own value rejected"
  config_check_unique KEY_NEXT F11 || fail "free value rejected"
  config_check_unique MODE type || fail "non-key checked"
}
