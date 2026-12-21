#!/bin/bash
set -e

CTX="k3d-cluster"
PROBE_POD="q18-dns-probe-$$"

cleanup() {
  kubectl --context "$CTX" delete pod "$PROBE_POD" -n egress-fix-ns --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Q18 S1: Verify NetworkPolicy broken-egress-policy permits egress on port 53 and DNS works

kubectl --context "$CTX" get networkpolicy broken-egress-policy -n egress-fix-ns || {
  echo "NetworkPolicy broken-egress-policy not found in namespace egress-fix-ns"
  exit 1
}

POLICY_TYPES=$(kubectl --context "$CTX" get networkpolicy broken-egress-policy -n egress-fix-ns -o jsonpath='{.spec.policyTypes}')
if ! echo "$POLICY_TYPES" | grep -q "Egress"; then
  echo "NetworkPolicy broken-egress-policy missing policyType 'Egress'"
  exit 1
fi

EGRESS_PORTS=$(kubectl --context "$CTX" get networkpolicy broken-egress-policy -n egress-fix-ns -o jsonpath='{.spec.egress[*].ports[*].port}')
if ! echo "$EGRESS_PORTS" | grep -q "53"; then
  echo "NetworkPolicy broken-egress-policy missing egress rule for port 53 (DNS). Got ports: $EGRESS_PORTS"
  exit 1
fi

# Run a temporary busybox pod labeled app=web-app so broken-egress-policy selects it.
# (nginx:1.25 in deploy/web-app does not ship nslookup.)
kubectl --context "$CTX" run "$PROBE_POD" -n egress-fix-ns --labels="app=web-app" --rm -i --restart=Never --pod-running-timeout=60s --image=busybox:1.35 --command -- nslookup kubernetes.default.svc.cluster.local >/dev/null

echo "Q18 S1: NetworkPolicy DNS policy and live resolution validated"
exit 0
