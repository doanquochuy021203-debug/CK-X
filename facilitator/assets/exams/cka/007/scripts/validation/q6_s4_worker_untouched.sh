#!/usr/bin/env bash
set -u
ctx=cka-c2
cp=cka-c2-control-plane
worker=cka-c2-worker
# Paired positive check: the control plane was upgraded (on a fresh cluster the worker is v1.36.4 and web is Available too).
image=$(kubectl --context "$ctx" -n kube-system get pod "kube-apiserver-$cp" -o jsonpath='{.spec.containers[?(@.name=="kube-apiserver")].image}' 2>/dev/null)
case "$image" in
  *:v1.37.0) ;;
  *) echo "kube-apiserver image is '$image', not v1.37.0" >&2; exit 1 ;;
esac
# The worker was not upgraded and is still Ready.
[ "$(kubectl --context "$ctx" get node "$worker" -o jsonpath='{.status.nodeInfo.kubeletVersion}' 2>/dev/null)" = v1.36.4 ] \
  || { echo "kubelet of $worker is not v1.36.4" >&2; exit 1; }
[ "$(kubectl --context "$ctx" get node "$worker" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" = True ] \
  || { echo "$worker is not Ready" >&2; exit 1; }
# The workload survived: Deployment web Available with 2 ready replicas (bounded wait).
deadline=$((SECONDS + 60))
until [ "$(kubectl --context "$ctx" -n default get deployment web -o jsonpath='{.status.readyReplicas}/{.status.conditions[?(@.type=="Available")].status}' 2>/dev/null)" = 2/True ]; do
  [ "$SECONDS" -lt "$deadline" ] || { echo 'deployment web is not Available with 2 ready replicas' >&2; exit 1; }
  sleep 5
done
exit 0
