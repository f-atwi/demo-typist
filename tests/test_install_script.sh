INSTALL_SH="$DEMO_TYPIST_ROOT/install.sh"

make_source_repo() {
  local d="$TMP/src repo"
  mkdir -p "$d"
  git -C "$d" init -q -b main
  printf '#!/bin/sh\necho democtl-v1\n' > "$d/democtl"
  chmod +x "$d/democtl"
  git -C "$d" add democtl
  git -C "$d" -c user.name=t -c user.email=t@example.invalid commit -q -m v1
  echo "$d"
}

run_install() {
  DEMO_TYPIST_REPO="$SRC" DEMO_TYPIST_DIR="$HOME/share/demo-typist" DEMO_TYPIST_BIN="$HOME/bin" \
    bash "$INSTALL_SH" "$@"
}

t_fresh_install_clones_and_links() {
  SRC=$(make_source_repo)
  run_install > "$TMP/out" 2>&1 || fail "install.sh failed: $(cat "$TMP/out")"
  assert_file "$HOME/share/demo-typist/democtl"
  [ -L "$HOME/bin/democtl" ] || fail "no symlink"
  assert_eq "$HOME/share/demo-typist/democtl" "$(readlink "$HOME/bin/democtl")" "link target"
  assert_eq "democtl-v1" "$("$HOME/bin/democtl")" "link runs"
  assert_contains "$TMP/out" "democtl install"
}

t_never_uses_sudo_or_apt() {
  SRC=$(make_source_repo)
  run_install > /dev/null 2>&1
  [ ! -s "$STUB_LOG" ] || { assert_not_contains "$STUB_LOG" "sudo"; assert_not_contains "$STUB_LOG" "apt-get"; }
}

t_rerun_updates_checkout() {
  SRC=$(make_source_repo)
  run_install > /dev/null 2>&1
  printf '#!/bin/sh\necho democtl-v2\n' > "$SRC/democtl"
  git -C "$SRC" -c user.name=t -c user.email=t@example.invalid commit -q -am v2
  run_install > "$TMP/out" 2>&1 || fail "rerun failed: $(cat "$TMP/out")"
  assert_eq "democtl-v2" "$("$HOME/bin/democtl")" "updated"
}

t_piped_from_stdin_works() {
  SRC=$(make_source_repo)
  DEMO_TYPIST_REPO="$SRC" DEMO_TYPIST_DIR="$HOME/share/demo-typist" DEMO_TYPIST_BIN="$HOME/bin" \
    bash < "$INSTALL_SH" > "$TMP/out" 2>&1 || fail "piped install failed: $(cat "$TMP/out")"
  assert_file "$HOME/share/demo-typist/democtl"
}

t_refuses_to_overwrite_existing_file_in_bin() {
  SRC=$(make_source_repo)
  mkdir -p "$HOME/bin"
  echo mine > "$HOME/bin/democtl"
  if run_install > "$TMP/out" 2>&1; then fail "should refuse"; fi
  assert_eq "mine" "$(cat "$HOME/bin/democtl")" "untouched"
  assert_contains "$TMP/out" "$HOME/bin/democtl"
}

t_refuses_non_git_target_dir() {
  SRC=$(make_source_repo)
  mkdir -p "$HOME/share/demo-typist"
  echo keep > "$HOME/share/demo-typist/notes.txt"
  if run_install > "$TMP/out" 2>&1; then fail "should refuse"; fi
  assert_eq "keep" "$(cat "$HOME/share/demo-typist/notes.txt")" "untouched"
}

t_dirty_checkout_is_not_clobbered() {
  SRC=$(make_source_repo)
  run_install > /dev/null 2>&1
  echo local-edit >> "$HOME/share/demo-typist/democtl"
  printf '#!/bin/sh\necho democtl-v2\n' > "$SRC/democtl"
  git -C "$SRC" -c user.name=t -c user.email=t@example.invalid commit -q -am v2
  if run_install > "$TMP/out" 2>&1; then fail "update over local edits should fail"; fi
  assert_contains "$HOME/share/demo-typist/democtl" "local-edit"
}

t_warns_when_bin_not_on_path() {
  SRC=$(make_source_repo)
  run_install > "$TMP/out" 2>&1 || fail "install failed"
  assert_contains "$TMP/out" "not on your PATH"
}

t_missing_git_is_clear_error() {
  SRC=$(make_source_repo)
  local nogit="$TMP/nogit"; mkdir -p "$nogit"
  ln -s "$(command -v bash)" "$nogit/bash"
  if PATH="$nogit" DEMO_TYPIST_REPO="$SRC" DEMO_TYPIST_DIR="$HOME/share/demo-typist" DEMO_TYPIST_BIN="$HOME/bin" \
       "$nogit/bash" "$INSTALL_SH" > "$TMP/out" 2>&1; then fail "should fail without git"; fi
  assert_contains "$TMP/out" "git is required"
}
