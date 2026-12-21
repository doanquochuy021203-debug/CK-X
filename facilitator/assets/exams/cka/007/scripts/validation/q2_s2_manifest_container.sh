#!/usr/bin/env bash
set -u
# On cka-c3-control-plane2 the manifest must be valid YAML again (no TAB characters) and the kubelet must run a
# kube-apiserver container from it. (The stale mirror pod is not a valid signal: it stays listed while the node is broken.)
ckx-node cka-c3-control-plane2 <<'NODE'
set -u
man=/etc/kubernetes/manifests/kube-apiserver.yaml
[ -f "$man" ] || { echo "$man is missing" >&2; exit 1; }
if grep -q "$(printf '\t')" "$man"; then echo "$man still contains TAB characters" >&2; exit 1; fi
grep -q '^  containers:' "$man" || { echo "$man has no pod spec containers list" >&2; exit 1; }
[ -n "$(crictl ps --name kube-apiserver --state running -q 2>/dev/null)" ] || { echo 'no running kube-apiserver container' >&2; exit 1; }
exit 0
NODE
