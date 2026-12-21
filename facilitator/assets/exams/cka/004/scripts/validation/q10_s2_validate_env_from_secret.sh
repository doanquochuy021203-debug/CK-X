#!/bin/bash
set -e

# Q10 S2: Kiểm tra Pod secret-consumer dùng env vars từ secret app-credentials

kubectl --context k3d-cluster get pod secret-consumer -n secret-ns || {
  echo "Pod secret-consumer not found in namespace secret-ns"
  exit 1
}

# Kiểm tra env APP_USER từ secret
APP_USER_KEY=$(kubectl --context k3d-cluster get pod secret-consumer -n secret-ns -o jsonpath='{.spec.containers[0].env[*].name}')
if ! echo "$APP_USER_KEY" | grep -q "APP_USER"; then
  echo "Pod secret-consumer missing env var 'APP_USER'"
  exit 1
fi

# Kiểm tra APP_PASS
if ! echo "$APP_USER_KEY" | grep -q "APP_PASS"; then
  echo "Pod secret-consumer missing env var 'APP_PASS'"
  exit 1
fi

# Kiểm tra valueFrom secretKeyRef trỏ đến app-credentials
SECRET_REF=$(kubectl --context k3d-cluster get pod secret-consumer -n secret-ns -o jsonpath='{.spec.containers[0].env[*].valueFrom.secretKeyRef.name}')
if ! echo "$SECRET_REF" | grep -q "app-credentials"; then
  echo "Pod env vars do not reference secret 'app-credentials'. Got: $SECRET_REF"
  exit 1
fi

kubectl --context k3d-cluster exec -n secret-ns secret-consumer -- sh -c 'test "$APP_USER" = admin && test "$APP_PASS" = S3cur3P@ss'

echo "Q10 S2: Secret-backed environment values validated in the running pod"
exit 0
