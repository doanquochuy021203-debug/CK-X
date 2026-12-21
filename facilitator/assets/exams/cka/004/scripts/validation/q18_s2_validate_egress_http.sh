#!/bin/bash
set -e

CTX="k3d-cluster"
ALLOW_POD="q18-http-allow-$$"
DENY_POD="q18-http-deny-$$"

cleanup() {
  kubectl --context "$CTX" delete pod "$ALLOW_POD" "$DENY_POD" -n egress-fix-ns --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Q18 S2: Verify NetworkPolicy permits egress on ports 80/443 and blocks port 8080

kubectl --context "$CTX" get networkpolicy broken-egress-policy -n egress-fix-ns || {
  echo "NetworkPolicy broken-egress-policy not found in namespace egress-fix-ns"
  exit 1
}

EGRESS_PORTS=$(kubectl --context "$CTX" get networkpolicy broken-egress-policy -n egress-fix-ns -o jsonpath='{.spec.egress[*].ports[*].port}')

if ! echo "$EGRESS_PORTS" | grep -q "80"; then
  echo "NetworkPolicy broken-egress-policy missing egress rule for port 80 (HTTP). Got ports: $EGRESS_PORTS"
  exit 1
fi

if ! echo "$EGRESS_PORTS" | grep -q "443"; then
  echo "NetworkPolicy broken-egress-policy missing egress rule for port 443 (HTTPS). Got ports: $EGRESS_PORTS"
  exit 1
fi

# Wait (bounded) for egress-target deployment to be ready before running allow/deny probes.
TARGET_READY=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  AVAIL=$(kubectl --context "$CTX" get deployment egress-target -n egress-fix-ns -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "")
  if [[ "${AVAIL:-0}" -ge 1 ]]; then
    TARGET_READY=1
    break
  fi
  sleep 2
done
if [[ "$TARGET_READY" -ne 1 ]]; then
  echo "Q18 prerequisite deployment egress-target is not ready"
  exit 1
fi

# Allow check: temporary busybox pod with label app=web-app must reach port 80.
kubectl --context "$CTX" run "$ALLOW_POD" -n egress-fix-ns --labels="app=web-app" --rm -i --restart=Never --pod-running-timeout=60s --image=busybox:1.35 --command -- wget -T 5 -qO- http://egress-target-svc/ >/dev/null

# Deny check: temporary busybox pod with label app=web-app must NOT reach port 8080 (targetPort 8080).
# kube-router programs policy rules a few seconds after a pod starts, so wait first and then probe three times.
if kubectl --context "$CTX" run "$DENY_POD" -n egress-fix-ns --labels="app=web-app" --rm -i --restart=Never --pod-running-timeout=60s --image=busybox:1.35 --command -- sh -c 'sleep 8; for i in 1 2 3; do wget -T 3 -qO- http://egress-target-svc:8080/ >/dev/null 2>&1 && exit 0; sleep 1; done; exit 1' >/dev/null 2>&1; then
  echo "NetworkPolicy unexpectedly permits egress to port 8080"
  exit 1
fi

echo "Q18 S2: NetworkPolicy port configuration and live allow/deny HTTP egress validated"
exit 0
