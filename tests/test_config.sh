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
