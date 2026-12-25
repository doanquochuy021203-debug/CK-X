#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 28
reset_work
reset_ns frontend backend database

for ns in $(k get namespaces -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -E '^q28-probe-' || true); do
  k delete namespace "$ns" --ignore-not-found --timeout=60s || true
done
