# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
CONF=${DEMO_TYPIST_CONFIG:-$HOME/.config/demo-typist}
STATE=${DEMO_TYPIST_STATE:-$HOME/.local/state/demo-typist}
ROOT=${DEMO_TYPIST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}

die() { echo "$*" >&2; exit 1; }
say() { echo "$*"; }
