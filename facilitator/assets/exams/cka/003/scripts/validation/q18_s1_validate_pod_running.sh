#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

D=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.spec.replicas}')
R=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.readyReplicas}')
A=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.availableReplicas}')
U=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.updatedReplicas}')
UNAVAIL=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.unavailableReplicas}')

if [[ "$D" != "2" || "$R" != "$D" || "$A" != "$D" || "$U" != "$D" || ( -n "$UNAVAIL" && "$UNAVAIL" != "0" ) ]]; then
  echo "Deployment stuck-deploy not fully rolled back and ready (desired='$D', updated='$U', ready='$R', available='$A', unavailable='$UNAVAIL')" >&2
  exit 1
fi

echo "Deployment stuck-deploy has all $D replicas updated, ready, and available - validation successful"
exit 0
