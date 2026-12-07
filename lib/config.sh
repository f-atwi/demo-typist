source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

config_defaults() {
  cat <<'D'
MODE=type
TYPIST_MS=85
NOTIFY=1
KEY_PICK=F5
KEY_RESET=F6
KEY_BACK=F7
KEY_PAUSE=F8
KEY_NEXT=F9
KEY_AGAIN=F10
KEY_STOP=<Super>F4
D
}

config_names() { config_defaults | cut -d= -f1; }

_config_valid() { config_names | grep -qxF -- "$1"; }

_config_quote() {
  local q="'\\''"
  printf "'%s'" "${1//\'/$q}"
}

_config_unquote() {
  local v=$1 q="'\\''" a="'"
  v=${v#"$a"}; v=${v%"$a"}
  printf '%s' "${v//"$q"/"$a"}"
}

config_init() {
  [ -e "$CONF/config" ] && return 0
  mkdir -p "$CONF" || die "cannot create $CONF"
  local line
  while IFS= read -r line; do
    printf '%s=%s\n' "${line%%=*}" "$(_config_quote "${line#*=}")"
  done < <(config_defaults) > "$CONF/config"
}

config_get() {
  local name=$1 line val found=0
  _config_valid "$name" || die "unknown config name: $name"
  if [ "$name" == MODE ] && [ -n "${DEMO_MODE:-}" ]; then
    printf '%s\n' "$DEMO_MODE"; return 0
  fi
  if [ -f "$CONF/config" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      if [[ "$line" == "$name="* ]]; then val=${line#*=}; found=1; fi
    done < "$CONF/config"
  fi
  if [ "$found" -eq 1 ]; then
    _config_unquote "$val"; echo
  else
    config_defaults | while IFS= read -r line; do
      [ "${line%%=*}" == "$name" ] && printf '%s\n' "${line#*=}"
    done
  fi
}

config_set() {
  local name=$1 value=$2 line tmp
  _config_valid "$name" || die "unknown config name: $name"
  mkdir -p "$CONF" || die "cannot create $CONF"
  tmp=$(mktemp "$CONF/config.XXXXXX") || die "mktemp failed"
  if [ -f "$CONF/config" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      [[ "$line" == "$name="* ]] || printf '%s\n' "$line"
    done < "$CONF/config" > "$tmp"
  fi
  printf '%s=%s\n' "$name" "$(_config_quote "$value")" >> "$tmp"
  mv "$tmp" "$CONF/config"
}
