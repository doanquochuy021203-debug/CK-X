#!/bin/bash
set -e

CTX="k3d-cluster"

# Q12 S2: Verify both containers share emptyDir volume log-vol at /var/log and sidecar reads log

kubectl --context "$CTX" get pod sidecar-pod -n sidecar-ns || {
  echo "Pod sidecar-pod not found in namespace sidecar-ns"
  exit 1
}

EMPTY_DIR=$(kubectl --context "$CTX" get pod sidecar-pod -n sidecar-ns -o jsonpath='{.spec.volumes[?(@.name=="log-vol")].emptyDir}')
if [[ -z "$EMPTY_DIR" ]]; then
  echo "Pod sidecar-pod missing emptyDir volume named 'log-vol'"
  exit 1
fi

# Match mounts by container name and mountPath to avoid container ordering or kube-api-access-* issues.
APP_VOL=$(kubectl --context "$CTX" get pod sidecar-pod -n sidecar-ns -o jsonpath='{.spec.containers[?(@.name=="app")].volumeMounts[?(@.mountPath=="/var/log")].name}')
SIDECAR_VOL=$(kubectl --context "$CTX" get pod sidecar-pod -n sidecar-ns -o jsonpath='{.spec.containers[?(@.name=="log-collector")].volumeMounts[?(@.mountPath=="/var/log")].name}')

if [[ "$APP_VOL" != "log-vol" ]] || [[ "$SIDECAR_VOL" != "log-vol" ]]; then
  echo "Both app and log-collector must mount log-vol at /var/log. Got app='$APP_VOL', log-collector='$SIDECAR_VOL'"
  exit 1
fi

kubectl --context "$CTX" exec -n sidecar-ns sidecar-pod -c log-collector -- sh -c 'for i in 1 2 3 4 5 6 7 8 9 10; do grep -q "app log" /var/log/app.log && exit 0; sleep 1; done; exit 1'

echo "Q12 S2: Sidecar can read log data written by the app container"
exit 0
