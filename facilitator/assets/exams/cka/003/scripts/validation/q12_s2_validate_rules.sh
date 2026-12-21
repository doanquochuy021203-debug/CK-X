#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

POD=q12-ingress-check
cleanup() { kubectl delete pod "$POD" -n ingress-ns --ignore-not-found=true --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

kubectl get ingress multi-path-ingress -n ingress-ns >/dev/null || {
  echo "Ingress multi-path-ingress not found in namespace ingress-ns" >&2
  exit 1
}

CLASS=$(kubectl get ingress multi-path-ingress -n ingress-ns -o jsonpath='{.spec.ingressClassName}')
HOST=$(kubectl get ingress multi-path-ingress -n ingress-ns -o jsonpath='{.spec.rules[0].host}')
[[ "$CLASS" == "traefik" ]] || { echo "Expected ingressClassName 'traefik', got '$CLASS'" >&2; exit 1; }
[[ "$HOST" == "exam.local" ]] || { echo "Expected host 'exam.local', got '$HOST'" >&2; exit 1; }

kubectl delete pod "$POD" -n ingress-ns --ignore-not-found=true >/dev/null 2>&1 || true
kubectl run "$POD" -n ingress-ns --image=curlimages/curl:8.12.1 --restart=Never --command -- sh -c 'sleep 36000'

ready=0
for ((attempt=0; attempt<45; attempt++)); do
  [[ $(kubectl get pod "$POD" -n ingress-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true) == "True" ]] && { ready=1; break; }
  sleep 2
done
[[ "$ready" == 1 ]] || { echo "Temporary probe pod $POD did not become Ready" >&2; exit 1; }

TRAEFIK_IP=$(kubectl get service traefik -n kube-system -o jsonpath='{.spec.clusterIP}')
APP1_BODY=$(kubectl exec -n ingress-ns "$POD" -- curl --fail --silent --show-error --max-time 5 -H 'Host: exam.local' "http://$TRAEFIK_IP/app1/")
[[ "$APP1_BODY" == *"app1-ok"* ]] || { echo "Unexpected /app1/ response: $APP1_BODY" >&2; exit 1; }

APP2_BODY=$(kubectl exec -n ingress-ns "$POD" -- curl --fail --silent --show-error --max-time 5 -H 'Host: exam.local' "http://$TRAEFIK_IP/app2/")
[[ "$APP2_BODY" == *"app2-ok"* ]] || { echo "Unexpected /app2/ response: $APP2_BODY" >&2; exit 1; }

echo "Ingress routing through Traefik verified for /app1/ and /app2/ - validation successful"
exit 0
