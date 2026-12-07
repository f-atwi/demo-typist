t_harness_isolates_home() {
  [ "$HOME" != "$REAL_HOME" ] || fail "HOME not isolated"
  assert_file "$HOME/.keep"
  gsettings set org.x key "['a', 'b']"
  assert_eq "['a', 'b']" "$(gsettings get org.x key)" "gsettings roundtrip"
  assert_eq "@as []" "$(gsettings get org.x custom-keybindings)" "unset keybindings"
}
t_common_paths_follow_temp_env() {
  source "$DEMO_TYPIST_ROOT/lib/common.sh"
  assert_eq "$DEMO_TYPIST_CONFIG" "$CONF" "CONF"
  assert_eq "$DEMO_TYPIST_STATE" "$STATE" "STATE"
}
t_gsettings_stub_reset_is_exact() {
  gsettings set org.x key 1
  gsettings set org.x key2 2
  gsettings set org.xy key 3
  gsettings reset org.x key
  assert_eq "" "$(gsettings get org.x key)" "reset key"
  assert_eq "2" "$(gsettings get org.x key2)" "key2 kept"
  assert_eq "3" "$(gsettings get org.xy key)" "other schema kept"
}
t_gsettings_stub_list_recursively() {
  gsettings set org.a k1 1
  gsettings set org.b k2 2
  assert_eq "org.a k1 1" "$(gsettings list-recursively org.a)" "filtered"
  assert_eq "2" "$(gsettings list-recursively | wc -l)" "all"
}
