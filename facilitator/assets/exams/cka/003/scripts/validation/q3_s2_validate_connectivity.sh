#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

POD=q3-curl-check
cleanup() { kubectl delete pod "$POD" -n troubleshoot-svc --ignore-not-found=true --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

kubectl delete pod "$POD" -n troubleshoot-svc --ignore-not-found=true >/dev/null 2>&1 || true
SVC_IP=$(kubectl get service web-svc -n troubleshoot-svc -o jsonpath='{.spec.clusterIP}')
kubectl run "$POD" -n troubleshoot-svc --image=curlimages/curl:8.12.1 --restart=Never --command -- \
  sh -c "curl --fail --silent --show-error --max-time 5 http://$SVC_IP/ >/dev/null"

for ((attempt=0; attempt<45; attempt++)); do
  phase=$(kubectl get pod "$POD" -n troubleshoot-svc -o jsonpath='{.status.phase}' 2>/dev/null || true)
  [[ "$phase" == "Succeeded" ]] && { echo "curl from temporary pod to web-svc succeeded"; exit 0; }
  [[ "$phase" == "Failed" ]] && break
  sleep 2
done

echo "curl from temporary pod to web-svc failed" >&2
exit 1
