#!/usr/bin/env bash
set -u
# Q14: namespace edge-lab with ConfigMap edge-config (key edge.conf) and Secret edge-tls (type Opaque, key tls.crt).
# The candidate creates Deployment edge; a re-run deletes it again.
ctx=cka-c1
ns=edge-lab
kc() { kubectl --context "$ctx" "$@"; }
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

kc create namespace "$ns" --dry-run=client -o yaml | kc apply -f - || exit 1

# Reset: remove the candidate's Deployment with its ReplicaSets and Pods.
k delete deployment edge --ignore-not-found=true --cascade=foreground --timeout=120s || exit 1
end=$((SECONDS + 120))
while [ -n "$(k get rs,pods -l app=edge -o name 2>/dev/null)" ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'old edge ReplicaSets/Pods still present' >&2; exit 1; }
  sleep 3
done

# ConfigMap and Secret are deleted and recreated so candidate edits are reverted.
k delete configmap edge-config --ignore-not-found=true || exit 1
k delete secret edge-tls --ignore-not-found=true || exit 1
k apply -f - <<'EOF' || exit 1
apiVersion: v1
kind: ConfigMap
metadata:
  name: edge-config
  namespace: edge-lab
data:
  edge.conf: |
    # edge proxy settings
    server_name edge.ckx.local;
    upstream_timeout 30s;
---
apiVersion: v1
kind: Secret
metadata:
  name: edge-tls
  namespace: edge-lab
type: Opaque
stringData:
  tls.crt: |
    -----BEGIN CERTIFICATE-----
    Q0tYLUVER0UtREVNTy1DRVJUSUZJQ0FURQ==
    -----END CERTIFICATE-----
EOF
k get configmap,secret
kc get nodes -o wide
exit 0
