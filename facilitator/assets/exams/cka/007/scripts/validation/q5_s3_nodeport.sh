#!/usr/bin/env bash
set -u
ctx=cka-c3
node=cka-c3-control-plane3
# Fail fast: without a Ready kube-proxy on the node the NodePort cannot be programmed.
kp=$(kubectl --context "$ctx" --request-timeout=15s -n kube-system get pods -l k8s-app=kube-proxy --field-selector "spec.nodeName=$node" -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null)
printf '%s\n' "$kp" | grep -qx True || { echo "kube-proxy is not Ready on $node" >&2; exit 1; }
[ "$(kubectl --context "$ctx" --request-timeout=15s -n svc-lab get service orders -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null)" = 30090 ] \
  || { echo 'Service svc-lab/orders does not use nodePort 30090' >&2; exit 1; }
# Behaviour: HTTP 200 on NodePort 30090 from the node itself (localhost, or the node IP if localhost NodePorts are off).
code=
for _ in $(seq 1 10); do
  # shellcheck disable=SC2016 # expanded on the node
  code=$(ckx-node "$node" 'for a in 127.0.0.1 $(hostname -i); do c=$(curl -s -m 4 -o /dev/null -w "%{http_code}" "http://$a:30090/"); [ "$c" = 200 ] && break; done; echo "$c"' 2>/dev/null | tail -n 1 | tr -d '\r')
  [ "$code" = 200 ] && exit 0
  sleep 3
done
echo "NodePort 30090 on $node returned '$code', expected 200" >&2
exit 1
