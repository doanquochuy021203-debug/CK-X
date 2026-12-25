#!/bin/bash
set -euo pipefail
cd /tmp/exam-assets/scripts
mkdir -p /tmp/exam
prepare() {
  local id
  for id in "$@"; do
    echo "Preparing Q$id"
    "setup/q${id}_setup.sh" || { echo "Q$id setup failed" >&2; return 1; }
  done
}
# Keep tasks sharing the apps namespace in the same group.
prepare 11 03 06 & apps=$!
prepare 01 08 09 14 & services=$!
prepare 02 04 05 07 & diagnostics=$!
prepare 10 12 13 15 & maintenance=$!
failed=0
for pid in "$apps" "$services" "$diagnostics" "$maintenance"; do
  wait "$pid" || failed=1
done
exit "$failed"
