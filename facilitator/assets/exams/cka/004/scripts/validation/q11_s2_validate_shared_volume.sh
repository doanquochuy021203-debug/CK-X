#!/bin/bash
set -e

CTX="k3d-cluster"

# Q11 S2: Verify init-pod is Running and shares an emptyDir volume between init-writer and app

kubectl --context "$CTX" get pod init-pod -n init-ns || {
  echo "Pod init-pod not found in namespace init-ns"
  exit 1
}

READY_STATUS=$(kubectl --context "$CTX" get pod init-pod -n init-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod init-pod is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

# Match mounts by container name and mountPath to avoid ordering or kube-api-access-* token mount issues.
INIT_VOL=$(kubectl --context "$CTX" get pod init-pod -n init-ns -o jsonpath='{.spec.initContainers[?(@.name=="init-writer")].volumeMounts[?(@.mountPath=="/init-data")].name}')
MAIN_VOL=$(kubectl --context "$CTX" get pod init-pod -n init-ns -o jsonpath='{.spec.containers[?(@.name=="app")].volumeMounts[?(@.mountPath=="/app-data")].name}')

if [[ -z "$INIT_VOL" ]] || [[ -z "$MAIN_VOL" ]] || [[ "$INIT_VOL" != "$MAIN_VOL" ]]; then
  echo "init-writer (/init-data) and app (/app-data) must share the same volume. Got init='$INIT_VOL', app='$MAIN_VOL'"
  exit 1
fi

EMPTY_DIR=$(kubectl --context "$CTX" get pod init-pod -n init-ns -o jsonpath="{.spec.volumes[?(@.name=='${INIT_VOL}')].emptyDir}")
if [[ -z "$EMPTY_DIR" ]]; then
  echo "Shared volume '$INIT_VOL' is not an emptyDir volume"
  exit 1
fi

kubectl --context "$CTX" exec -n init-ns init-pod -c app -- sh -c 'test "$(cat /app-data/status.txt)" = initialized'

echo "Q11 S2: Init container data is visible in the app container"
exit 0
