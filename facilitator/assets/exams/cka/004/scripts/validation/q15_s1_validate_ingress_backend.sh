#!/bin/bash
set -e

CTX="k3d-cluster"
PROBE_POD="q15-ingress-probe-$$"

cleanup() {
  kubectl --context "$CTX" delete pod "$PROBE_POD" -n ingress-fix-ns --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Q15 S1: Verify Ingress broken-ingress routes to correct-app-svc over HTTP

kubectl --context "$CTX" get ingress broken-ingress -n ingress-fix-ns || {
  echo "Ingress broken-ingress not found in namespace ingress-fix-ns"
  exit 1
}

BACKEND_SVC=$(kubectl --context "$CTX" get ingress broken-ingress -n ingress-fix-ns -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.name}')
if [[ "$BACKEND_SVC" != "correct-app-svc" ]]; then
  echo "Ingress backend service name incorrect. Expected 'correct-app-svc', got '$BACKEND_SVC'"
  exit 1
fi

# Verify live HTTP routing through the in-cluster Traefik Service. k3d
# env-setup does not publish ingress ports on the jumphost/host.
PROBE_OK=0
for _ in 1 2 3; do
  if kubectl --context "$CTX" run "$PROBE_POD" -n ingress-fix-ns --rm -i --restart=Never --pod-running-timeout=60s --image=curlimages/curl:8.12.1 --command -- curl --fail --silent --show-error --connect-timeout 3 --max-time 10 --connect-to app.exam.local:80:traefik.kube-system.svc.cluster.local:80 http://app.exam.local/ >/dev/null; then
    PROBE_OK=1
    break
  fi
  cleanup
  sleep 2
done
if [[ "$PROBE_OK" -ne 1 ]]; then
  echo "HTTP probe via traefik.kube-system.svc.cluster.local:80 failed for app.exam.local"
  exit 1
fi

echo "Q15 S1: Ingress backend and live HTTP routing validated"
exit 0
