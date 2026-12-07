#!/usr/bin/env bash
DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
pass=0; failed=0
for f in "$DIR"/test_*.sh; do
  [ -e "$f" ] || continue
  base=$(basename "$f" .sh); base=${base#test_}
  if [ -n "${1:-}" ] && [[ "$base" != *"$1"* ]]; then continue; fi
  for t in $(bash -c 'source "$1"; declare -F | awk "{print \$3}" | grep "^t_"' _ "$f"); do
    out=$(bash -c 'source "$1/lib.sh"; source "$2"; setup_env; trap teardown_env EXIT; "$3"' _ "$DIR" "$f" "$t" 2>&1)
    if [ $? -eq 0 ]; then echo "PASS $t"; pass=$((pass+1))
    else echo "FAIL $t"; [ -n "$out" ] && echo "$out"; failed=$((failed+1)); fi
  done
done
echo "$pass passed, $failed failed"
[ "$failed" -eq 0 ]
