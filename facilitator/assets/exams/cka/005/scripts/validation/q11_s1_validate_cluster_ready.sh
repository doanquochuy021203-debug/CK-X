#!/usr/bin/env bash
set -u
node_ready=$(kubectl --context cka-c3 get nodes -o jsonpath='{.items[?(@.metadata.name=="cka-c3-control-plane")].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
[ "$node_ready" = True ] || exit 1
coredns=$(kubectl --context cka-c3 -n kube-system get pods -l k8s-app=kube-dns -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null || true)
printf '%s\n' "$coredns" | grep -qx True
