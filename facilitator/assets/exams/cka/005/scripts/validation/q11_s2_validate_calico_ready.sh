#!/usr/bin/env bash
set -u
desired=$(kubectl --context cka-c3 -n kube-system get daemonset calico-node -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || true)
ready=$(kubectl --context cka-c3 -n kube-system get daemonset calico-node -o jsonpath='{.status.numberReady}' 2>/dev/null || true)
[ -n "$desired" ] && [ "$desired" -gt 0 ] && [ "$ready" = "$desired" ]
