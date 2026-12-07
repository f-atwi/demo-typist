REAL_HOME=${REAL_HOME:-$HOME}
export REAL_HOME
TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

fail() { echo "  $*" >&2; exit 1; }

setup_env() {
  TMP=$(mktemp -d)
  export HOME="$TMP/home" XDG_RUNTIME_DIR="$TMP/run"
  mkdir -p "$HOME" "$XDG_RUNTIME_DIR"
  : > "$HOME/.keep"
  export DEMO_TYPIST_CONFIG="$HOME/.config/demo-typist"
  export DEMO_TYPIST_STATE="$HOME/.local/state/demo-typist"
  export DEMO_TYPIST_UDEV_RULE="$TMP/99-demo-typist.rules"
  export DEMO_TYPIST_ROOT="$(dirname "$TESTS_DIR")"
  export STUB_LOG="$TMP/stub.log" STUB_GSETTINGS="$TMP/gsettings.db"
  : > "$STUB_LOG"; : > "$STUB_GSETTINGS"
  export PATH="$TESTS_DIR/stubs:$PATH"
}
teardown_env() { [ -n "${TMP:-}" ] && rm -rf "$TMP"; }

assert_eq() { [ "$1" == "$2" ] || fail "$3: expected [$1] got [$2]"; }
assert_file() { [ -e "$1" ] || fail "missing file: $1"; }
assert_no_file() { [ ! -e "$1" ] || fail "unexpected file: $1"; }
assert_contains() { grep -qF -- "$2" "$1" || fail "$1 lacks [$2]"; }
assert_not_contains() { ! grep -qF -- "$2" "$1" || fail "$1 contains [$2]"; }
