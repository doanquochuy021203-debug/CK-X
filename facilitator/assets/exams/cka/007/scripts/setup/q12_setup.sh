#!/usr/bin/env bash
set -u
# Q12: default CoreDNS on cka-c1 (restored from a one-time backup) and Service dns-rw/postgres.
ctx=cka-c1
ns=dns-rw
k() { kubectl --context "$ctx" "$@"; }
tmp_orig=$(mktemp) || exit 1
tmp_cur=$(mktemp) || { rm -f "$tmp_orig"; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { rm -f "$tmp_orig" "$tmp_cur"; }
trap cleanup EXIT

# Back up the original Corefile once (only if the backup does not exist yet).
if ! k -n kube-system get configmap ckx-q12-corefile >/dev/null 2>&1; then
  k -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' >"$tmp_orig" || exit 1
  [ -s "$tmp_orig" ] || { echo 'cannot read the CoreDNS Corefile' >&2; exit 1; }
  k -n kube-system create configmap ckx-q12-corefile --from-file=Corefile="$tmp_orig" >/dev/null || exit 1
fi
k -n kube-system get configmap ckx-q12-corefile -o jsonpath='{.data.Corefile}' >"$tmp_orig" || exit 1
[ -s "$tmp_orig" ] || { echo 'backup ConfigMap kube-system/ckx-q12-corefile is empty' >&2; exit 1; }
k -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' >"$tmp_cur" 2>/dev/null || : >"$tmp_cur"

# Restore the original Corefile and restart CoreDNS only when it was changed (a re-run on an unsolved
# question does not restart CoreDNS needlessly).
if ! cmp -s "$tmp_orig" "$tmp_cur"; then
  k -n kube-system create configmap coredns --from-file=Corefile="$tmp_orig" --dry-run=client -o yaml \
    | k apply -f - >/dev/null || exit 1
  k -n kube-system rollout restart deployment/coredns >/dev/null || exit 1
fi
k -n kube-system rollout status deployment/coredns --timeout=120s >/dev/null 2>&1 || echo 'warning: coredns rollout not complete' >&2

k create namespace "$ns" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
k apply -f - >/dev/null <<'YAML' || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: postgres
  namespace: dns-rw
  labels: {app: postgres}
spec:
  replicas: 1
  selector:
    matchLabels: {app: postgres}
  template:
    metadata:
      labels: {app: postgres}
    spec:
      containers:
      - name: pg
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command: ["sh", "-c", "mkdir -p /w && echo pg > /w/index.html && exec httpd -f -p 5432 -h /w"]
        ports: [{containerPort: 5432, name: pg}]
        readinessProbe:
          tcpSocket: {port: 5432}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: postgres
  namespace: dns-rw
spec:
  type: ClusterIP
  selector: {app: postgres}
  ports: [{name: pg, port: 5432, targetPort: 5432}]
YAML
k -n "$ns" rollout status deployment/postgres --timeout=120s >/dev/null 2>&1 || echo 'warning: dns-rw/postgres not ready yet' >&2
exit 0
