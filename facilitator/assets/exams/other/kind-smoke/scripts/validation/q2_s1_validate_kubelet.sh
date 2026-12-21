#!/usr/bin/env bash
set -u
ready=$(kubectl --context cka-c2 get node cka-c2-worker -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null) || exit 1
[ "$ready" = "True" ] || exit 1
[ "$(ckx-node cka-c2-worker systemctl is-enabled kubelet 2>/dev/null)" = "enabled" ] || exit 1
[ "$(ckx-node cka-c2-worker systemctl is-active kubelet 2>/dev/null)" = "active" ]
