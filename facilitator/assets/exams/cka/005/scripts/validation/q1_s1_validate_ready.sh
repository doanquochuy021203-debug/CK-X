#!/usr/bin/env bash
set -u
ready=$(kubectl --context cka-c2 get node cka-c2-worker -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
[ "$ready" = True ]
