#!/usr/bin/env bash
set -u
replicas=$(kubectl --context cka-c2 -n controller-repair get deployment web-ctl -o jsonpath='{.status.replicas}' 2>/dev/null || true)
[ "$replicas" = 3 ] || exit 1
rs_replicas=$(kubectl --context cka-c2 -n controller-repair get rs -l app=web-ctl -o jsonpath='{.items[0].status.replicas}' 2>/dev/null || true)
[ "$rs_replicas" = 3 ]
