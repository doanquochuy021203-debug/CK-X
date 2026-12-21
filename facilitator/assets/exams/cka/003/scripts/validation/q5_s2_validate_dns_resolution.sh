#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

POD=q5-dns-check
cleanup() { kubectl delete pod "$POD" -n default --ignore-not-found=true --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

kubectl delete pod "$POD" -n default --ignore-not-found=true >/dev/null 2>&1 || true
kubectl run "$POD" -n default --image=busybox:1.36 --restart=Never --command -- \
  nslookup kubernetes.default.svc.cluster.local

for ((attempt=0; attempt<45; attempt++)); do
  phase=$(kubectl get pod "$POD" -n default -o jsonpath='{.status.phase}' 2>/dev/null || true)
  [[ "$phase" == "Succeeded" ]] && { echo "DNS lookup from temporary pod succeeded"; exit 0; }
  [[ "$phase" == "Failed" ]] && break
  sleep 2
done

echo "DNS lookup from temporary pod failed" >&2
exit 1
