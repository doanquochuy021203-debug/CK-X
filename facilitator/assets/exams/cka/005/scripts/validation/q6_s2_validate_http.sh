#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=catalog-lab
name="ckx-v-6-$$-$RANDOM"
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$name" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$name" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sh -c 'wget -S -T 5 -O /dev/null http://catalog.catalog-lab.svc.cluster.local:80/ 2>&1 | grep -q " 200 "' >/dev/null 2>&1 || exit 1
phase=
for _ in $(seq 1 45); do
  phase=$(kubectl --context "$ctx" -n "$ns" get pod "$name" -o jsonpath='{.status.phase}' 2>/dev/null)
  case "$phase" in Succeeded|Failed) break ;; esac
  sleep 2
done
[ "$phase" = Succeeded ]
