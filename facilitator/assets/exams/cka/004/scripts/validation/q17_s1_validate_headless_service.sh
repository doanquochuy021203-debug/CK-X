#!/bin/bash
set -e

CTX="k3d-cluster"
NS="dns-local-ns"

# Q17 S1: Service web-headless là headless (clusterIP None), selector khớp Pod web và có đủ endpoints

CLUSTER_IP=$(kubectl --context "$CTX" get service web-headless -n "$NS" -o jsonpath='{.spec.clusterIP}' 2>/dev/null) || {
  echo "Service web-headless not found in namespace $NS"
  exit 1
}
if [[ "$CLUSTER_IP" != "None" ]]; then
  echo "Service web-headless is not headless. clusterIP='$CLUSTER_IP'"
  exit 1
fi

SELECTOR=$(kubectl --context "$CTX" get service web-headless -n "$NS" -o jsonpath='{.spec.selector.app}')
if [[ "$SELECTOR" != "web" ]]; then
  echo "Service web-headless selector app is incorrect. Expected 'web', got '$SELECTOR'"
  exit 1
fi

ENDPOINT_COUNT=$(kubectl --context "$CTX" get endpoints web-headless -n "$NS" -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null | wc -w)
if [[ "$ENDPOINT_COUNT" -lt 2 ]]; then
  echo "Service web-headless has $ENDPOINT_COUNT endpoint address(es), expected 2"
  exit 1
fi

echo "Q17 S1: Service web-headless is headless with matching selector and endpoints"
exit 0
