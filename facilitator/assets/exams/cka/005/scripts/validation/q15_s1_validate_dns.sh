#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=dnslab
name="ckx-v-15-$$-$RANDOM"
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$name" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
# Fail fast: the answer file and the Corefile forward target are cheap to check before any DNS probe.
answer=$(tr -d '[:space:]' </home/candidate/exam/15/lookup.txt 2>/dev/null) || answer=
[ "$answer" = 10.96.0.250 ] || { echo '/home/candidate/exam/15/lookup.txt does not contain 10.96.0.250' >&2; exit 1; }
corefile=$(kubectl --context "$ctx" -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' 2>/dev/null) || corefile=
grep -q '10\.96\.0\.251' <<<"$corefile" && { echo 'CoreDNS Corefile still forwards corp.example to 10.96.0.251' >&2; exit 1; }
grep -Eq 'forward[[:space:]]+\.[[:space:]]+10\.96\.0\.250' <<<"$corefile" || { echo 'CoreDNS Corefile does not forward to 10.96.0.250' >&2; exit 1; }
kubectl --context "$ctx" -n kube-system rollout status deployment/coredns --timeout=90s >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" run "$name" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sh -c 'for i in $(seq 1 30); do nslookup app.corp.example 2>/dev/null | grep -Fxq "Address: 10.96.0.250" && nslookup kubernetes.default.svc.cluster.local 2>/dev/null | grep -Eq "^Address: [0-9.]+$" && { echo 10.96.0.250; exit 0; }; sleep 2; done; exit 1' >/dev/null 2>&1 || exit 1
phase=
for _ in $(seq 1 60); do
  phase=$(kubectl --context "$ctx" -n "$ns" get pod "$name" -o jsonpath='{.status.phase}' 2>/dev/null)
  case "$phase" in Succeeded|Failed) break ;; esac
  sleep 2
done
[ "$phase" = Succeeded ] || exit 1
kubectl --context "$ctx" -n "$ns" logs "$name" 2>/dev/null | grep -Fxq '10.96.0.250' || exit 1
answer=$(tr -d '[:space:]' </home/candidate/exam/15/lookup.txt 2>/dev/null) || exit 1
[ "$answer" = 10.96.0.250 ]
