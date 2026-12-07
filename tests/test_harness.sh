t_harness_isolates_home() {
  [ "$HOME" != "$REAL_HOME" ] || fail "HOME not isolated"
  assert_file "$HOME/.keep"
  gsettings set org.x key "['a', 'b']"
  assert_eq "['a', 'b']" "$(gsettings get org.x key)" "gsettings roundtrip"
  assert_eq "@as []" "$(gsettings get org.x custom-keybindings)" "unset keybindings"
}
