#!/bin/bash
set -euo pipefail
cd /tmp/exam-assets/scripts
mkdir -p /tmp/exam
prepare() {
  local id
  for id in "$@"; do
    echo "Preparing question $id"
    bash "setup/q$id"_setup.sh || { echo "Setup failed for question $id" >&2; return 1; }
  done
}
# The two prod workloads share a namespace. Keep namespace creation sequential.
prepare 13 04 & maintenance=$!
prepare 01 07 03 10 11 12 15 & workloads=$!
prepare 06 08 02 & networking=$!
prepare 14 05 09 & storage=$!
failed=0
for pid in "$maintenance" "$workloads" "$networking" "$storage"; do
  wait "$pid" || failed=1
done
exit "$failed"
