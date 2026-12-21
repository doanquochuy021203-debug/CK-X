#!/bin/bash
set -e

CTX="k3d-cluster"
NS="dns-local-ns"
PROBE_POD="q17-dns-probe-$$"

cleanup() {
  kubectl --context "$CTX" delete pod "$PROBE_POD" -n "$NS" --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Q17 S2: Pod tạm phân giải web-0.web-headless và web-1.web-headless ra đúng podIP của từng Pod

WEB0_IP=$(kubectl --context "$CTX" get pod web-0 -n "$NS" -o jsonpath='{.status.podIP}')
WEB1_IP=$(kubectl --context "$CTX" get pod web-1 -n "$NS" -o jsonpath='{.status.podIP}')
if [[ -z "$WEB0_IP" || -z "$WEB1_IP" ]]; then
  echo "Pods web-0/web-1 have no podIP. web-0='$WEB0_IP', web-1='$WEB1_IP'"
  exit 1
fi

DNS_OUTPUT=$(timeout 90 kubectl --context "$CTX" run "$PROBE_POD" -n "$NS" --rm -i --restart=Never --pod-running-timeout=60s --image=busybox:1.35 --command -- sh -c 'nslookup web-0.web-headless.dns-local-ns.svc.cluster.local; nslookup web-1.web-headless.dns-local-ns.svc.cluster.local') || {
  echo "Probe pod failed to resolve web-0/web-1.web-headless.$NS.svc.cluster.local"
  exit 1
}

if ! echo "$DNS_OUTPUT" | grep -qw "$WEB0_IP"; then
  echo "web-0.web-headless does not resolve to web-0 podIP $WEB0_IP. Output: $DNS_OUTPUT"
  exit 1
fi
if ! echo "$DNS_OUTPUT" | grep -qw "$WEB1_IP"; then
  echo "web-1.web-headless does not resolve to web-1 podIP $WEB1_IP. Output: $DNS_OUTPUT"
  exit 1
fi

echo "Q17 S2: web-0 and web-1 resolve via web-headless to their pod IPs"
exit 0
