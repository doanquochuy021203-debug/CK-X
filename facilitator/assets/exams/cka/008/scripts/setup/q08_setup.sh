#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 08
reset_work
reset_ns exercise-08
k uncordon cka-c2-worker >/dev/null 2>&1 || true
k wait --for=condition=Ready node/cka-c2-worker --timeout=60s >/dev/null 2>&1 || echo "warning: cka-c2-worker not Ready" >&2
