#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

FRONT=$(kubectl get pod -n netpol-ns -l app=frontend -o jsonpath='{.items[0].status.podIP}')
[[ -n "$FRONT" ]] || { echo "No frontend pod IP found in netpol-ns" >&2; exit 1; }

BACK=q13-backend-check
OTHER=q13-other-check
cleanup() { kubectl delete pod "$BACK" "$OTHER" -n netpol-ns --ignore-not-found=true --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

kubectl delete pod "$BACK" "$OTHER" -n netpol-ns --ignore-not-found=true >/dev/null 2>&1 || true
kubectl run "$BACK" -n netpol-ns --image=curlimages/curl:8.12.1 --labels=app=backend --restart=Never --command -- sh -c 'sleep 36000'
kubectl run "$OTHER" -n netpol-ns --image=curlimages/curl:8.12.1 --labels=app=other --restart=Never --command -- sh -c 'sleep 36000'

b=""
o=""
for ((attempt=0; attempt<45; attempt++)); do
  b=$(kubectl get pod "$BACK" -n netpol-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  o=$(kubectl get pod "$OTHER" -n netpol-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  [[ "$b" == "True" && "$o" == "True" ]] && break
  sleep 2
done
[[ "$b" == "True" && "$o" == "True" ]] || { echo "Temporary probe pods were not Ready (backend=$b, other=$o)" >&2; exit 1; }

kubectl exec -n netpol-ns "$BACK" -- curl --fail --silent --show-error --max-time 5 "http://$FRONT/" >/dev/null || {
  echo "Backend pod could not reach frontend pod" >&2
  exit 1
}

if kubectl exec -n netpol-ns "$OTHER" -- curl --fail --silent --show-error --max-time 5 "http://$FRONT/" >/dev/null 2>&1; then
  echo "Other ingress traffic unexpectedly allowed" >&2
  exit 1
fi

echo "NetworkPolicy verified: backend allowed, other denied - validation successful"
exit 0
