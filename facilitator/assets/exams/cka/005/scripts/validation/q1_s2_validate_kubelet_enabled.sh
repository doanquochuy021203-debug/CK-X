#!/usr/bin/env bash
set -u
[ "$(ckx-node cka-c2-worker systemctl is-enabled kubelet 2>/dev/null)" = enabled ] && [ "$(ckx-node cka-c2-worker systemctl is-active kubelet 2>/dev/null)" = active ]
