#!/bin/bash
set -e

CTX="k3d-cluster"
PROBE_POD="q7-allow-probe-$$"

cleanup() {
  kubectl --context "$CTX" delete pod "$PROBE_POD" -n netpol-isolation-ns --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Q7 S2: Verify NetworkPolicy uses namespaceSelector and enforces allow/deny

kubectl --context "$CTX" get networkpolicy ns-isolation-policy -n netpol-isolation-ns || {
  echo "NetworkPolicy ns-isolation-policy not found in namespace netpol-isolation-ns"
  exit 1
}

INGRESS_RULES=$(kubectl --context "$CTX" get networkpolicy ns-isolation-policy -n netpol-isolation-ns -o jsonpath='{.spec.ingress}')
if [[ -z "$INGRESS_RULES" ]] || [[ "$INGRESS_RULES" == "null" ]]; then
  echo "NetworkPolicy ns-isolation-policy has no ingress rules (should allow same-namespace)"
  exit 1
fi

NS_SELECTOR=$(kubectl --context "$CTX" get networkpolicy ns-isolation-policy -n netpol-isolation-ns -o jsonpath='{.spec.ingress[*].from[*].namespaceSelector}')
if [[ -z "$NS_SELECTOR" ]] || [[ "$NS_SELECTOR" == "null" ]]; then
  echo "NetworkPolicy ns-isolation-policy missing namespaceSelector in ingress rules. Got: $NS_SELECTOR"
  exit 1
fi

# Wait (bounded) for backend deployment and outsider pod to be ready so deny check cannot false-pass.
TARGET_READY=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  AVAIL=$(kubectl --context "$CTX" get deployment isolated-app -n netpol-isolation-ns -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "")
  OUT_READY=$(kubectl --context "$CTX" get pod netpol-outsider -n netpol-outsider-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "")
  if [[ "${AVAIL:-0}" -ge 1 ]] && [[ "$OUT_READY" == "True" ]]; then
    TARGET_READY=1
    break
  fi
  sleep 2
done
if [[ "$TARGET_READY" -ne 1 ]]; then
  echo "Q7 prerequisite pods (isolated-app / netpol-outsider) are not ready"
  exit 1
fi

# Allow check: same-namespace temporary busybox pod must reach isolated-app-svc with wget timeout.
kubectl --context "$CTX" run "$PROBE_POD" -n netpol-isolation-ns --rm -i --restart=Never --pod-running-timeout=60s --image=busybox:1.35 --command -- wget -T 5 -qO- http://isolated-app-svc/ >/dev/null

# Deny check: cross-namespace pod must NOT reach isolated-app-svc.
if kubectl --context "$CTX" exec -n netpol-outsider-ns netpol-outsider -- wget -T 5 -qO- http://isolated-app-svc.netpol-isolation-ns.svc.cluster.local/ >/dev/null 2>&1; then
  echo "Cross-namespace ingress unexpectedly succeeded"
  exit 1
fi

echo "Q7 S2: same-namespace traffic allowed and cross-namespace traffic denied"
exit 0
