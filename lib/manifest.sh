# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
MANIFEST() { echo "$STATE/manifest"; }

manifest_exists() { [ -s "$(MANIFEST)" ]; }
manifest_has() { [ -f "$(MANIFEST)" ] && grep -qxF -- "$1"$'\t'"$2" "$(MANIFEST)"; }
manifest_list() {
  [ -f "$(MANIFEST)" ] || return 0
  local k v
  while IFS=$'\t' read -r k v; do
    [ "$k" == "$1" ] && printf '%s\n' "$v"
  done < "$(MANIFEST)"
  return 0
}
manifest_add() {
  manifest_has "$1" "$2" && return 0
  mkdir -p "$STATE"
  printf '%s\t%s\n' "$1" "$2" >> "$(MANIFEST)"
}
manifest_remove() {
  [ -f "$(MANIFEST)" ] || return 0
  local tmp; tmp=$(mktemp)
  grep -vxF -- "$1"$'\t'"$2" "$(MANIFEST)" > "$tmp"
  if [ -s "$tmp" ]; then cat "$tmp" > "$(MANIFEST)"; else rm -f "$(MANIFEST)"; fi
  rm -f "$tmp"
}
