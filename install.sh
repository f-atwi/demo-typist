#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
#
# Bootstrap for demo-typist: clones (or updates) the repo and links `democtl` into
# your PATH directory. Never uses sudo and changes nothing else; the real system
# changes happen later, in `democtl install`, after you read its plan and confirm.
#
#   curl -fsSL https://raw.githubusercontent.com/f-atwi/demo-typist/main/install.sh | bash
#
# Environment overrides: DEMO_TYPIST_REPO, DEMO_TYPIST_REF, DEMO_TYPIST_DIR, DEMO_TYPIST_BIN.
set -euo pipefail

REPO=${DEMO_TYPIST_REPO:-https://github.com/f-atwi/demo-typist.git}
REF=${DEMO_TYPIST_REF:-main}
DIR=${DEMO_TYPIST_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/demo-typist}
BIN=${DEMO_TYPIST_BIN:-$HOME/.local/bin}

die() { echo "install.sh: $*" >&2; exit 1; }

command -v git >/dev/null || die "git is required (sudo apt install git)"

if [ -d "$DIR/.git" ]; then
  echo "Updating $DIR"
  git -C "$DIR" fetch --quiet origin "$REF" || die "could not fetch $REF from $REPO"
  git -C "$DIR" checkout --quiet "$REF" 2>/dev/null || git -C "$DIR" checkout --quiet -B "$REF" FETCH_HEAD
  git -C "$DIR" merge --quiet --ff-only FETCH_HEAD \
    || die "could not fast-forward $DIR (local changes or diverged history); fix or remove it and re-run"
elif [ -e "$DIR" ] && [ -n "$(ls -A "$DIR" 2>/dev/null)" ]; then
  die "$DIR exists and is not a demo-typist checkout; move it or set DEMO_TYPIST_DIR"
else
  echo "Cloning $REPO to $DIR"
  mkdir -p "$(dirname "$DIR")"
  git clone --quiet --branch "$REF" "$REPO" "$DIR" || die "clone failed"
fi

[ -x "$DIR/democtl" ] || die "$DIR/democtl not found or not executable"

mkdir -p "$BIN"
if [ -e "$BIN/democtl" ] && [ ! -L "$BIN/democtl" ]; then
  die "$BIN/democtl already exists and is not a symlink; remove it or set DEMO_TYPIST_BIN"
fi
ln -sfn "$DIR/democtl" "$BIN/democtl"

echo "Linked $BIN/democtl -> $DIR/democtl"
case ":$PATH:" in
  *":$BIN:"*) ;;
  *) echo "Note: $BIN is not on your PATH. Add it (e.g. to ~/.profile) or run $BIN/democtl directly." ;;
esac
cat <<EOF

Nothing on your system has been changed yet except the files above.
Next: review and run the real installer (it uses sudo for the udev rule and apt):

  democtl install
  democtl doctor
EOF
