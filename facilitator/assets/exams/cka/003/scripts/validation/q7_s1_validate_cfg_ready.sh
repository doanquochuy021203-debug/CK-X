#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }

# Q7 S1: Deployment cfg-app co du replicas va moi pod Ready (cho toi da ~60s)
NS=troubleshoot-cm
DESIRED=$(kubectl get deployment cfg-app -n "$NS" -o jsonpath='{.spec.replicas}' 2>/dev/null)
[[ -n "$DESIRED" ]] || { echo "Deployment cfg-app not found in namespace $NS" >&2; exit 1; }

# Fail fast: pods cannot start while an env reference points at a missing ConfigMap/Secret key.
while IFS='|' read -r CM CKEY SEC SKEY; do
  if [[ -n "$CM" ]]; then
    [[ -n "$(kubectl get configmap "$CM" -n "$NS" -o go-template="{{if index .data \"$CKEY\"}}y{{end}}" 2>/dev/null)" ]] \
      || { echo "cfg-app references missing key '$CKEY' in ConfigMap $CM" >&2; exit 1; }
  fi
  if [[ -n "$SEC" ]]; then
    [[ -n "$(kubectl get secret "$SEC" -n "$NS" -o go-template="{{if index .data \"$SKEY\"}}y{{end}}" 2>/dev/null)" ]] \
      || { echo "cfg-app references missing key '$SKEY' in Secret $SEC" >&2; exit 1; }
  fi
done < <(kubectl get deployment cfg-app -n "$NS" -o jsonpath='{range .spec.template.spec.containers[*].env[*]}{.valueFrom.configMapKeyRef.name}{"|"}{.valueFrom.configMapKeyRef.key}{"|"}{.valueFrom.secretKeyRef.name}{"|"}{.valueFrom.secretKeyRef.key}{"\n"}{end}' 2>/dev/null)

READY=0
for ((attempt=0; attempt<30; attempt++)); do
  READY=$(kubectl get pods -n "$NS" -l app=cfg-app -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null | awk '$0=="True"{n++} END{print n+0}')
  [[ "$READY" == "$DESIRED" ]] && break
  sleep 2
done

[[ "$READY" == "$DESIRED" ]] || { echo "Deployment cfg-app has $READY/$DESIRED Ready pod(s)" >&2; exit 1; }

echo "Deployment cfg-app has $READY/$DESIRED Ready pod(s) - validation successful"
exit 0
