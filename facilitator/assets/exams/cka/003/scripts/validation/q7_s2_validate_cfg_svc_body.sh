#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }

# Q7 S2: Secret app-secret co API_TOKEN=ckx-token-ok va Service cfg-svc tra HTTP body chua ckx-token-ok
NS=troubleshoot-cm
POD="q7-curl-check-$$"
cleanup() { kubectl delete pod "$POD" -n "$NS" --ignore-not-found=true --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

TOKEN=$(kubectl get secret app-secret -n "$NS" -o jsonpath='{.data.API_TOKEN}' 2>/dev/null | base64 -d 2>/dev/null)
[[ "$TOKEN" == "ckx-token-ok" ]] || { echo "Secret app-secret API_TOKEN is missing or not ckx-token-ok" >&2; exit 1; }

SVC_IP=$(kubectl get service cfg-svc -n "$NS" -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[[ -n "$SVC_IP" ]] || { echo "Service cfg-svc not found in namespace $NS" >&2; exit 1; }

kubectl run "$POD" -n "$NS" --image=busybox:1.35 --restart=Never --command -- \
  sh -c "wget -T 5 -qO- http://$SVC_IP/ | grep -q ckx-token-ok"

for ((attempt=0; attempt<45; attempt++)); do
  phase=$(kubectl get pod "$POD" -n "$NS" -o jsonpath='{.status.phase}' 2>/dev/null || true)
  [[ "$phase" == "Succeeded" ]] && { echo "cfg-svc returned body containing ckx-token-ok - validation successful"; exit 0; }
  [[ "$phase" == "Failed" ]] && break
  sleep 2
done

echo "cfg-svc did not return body containing ckx-token-ok" >&2
exit 1
