#!/bin/bash
set -e

# Q10 S1: Kiểm tra Secret app-credentials tồn tại với đúng keys

kubectl --context k3d-cluster get secret app-credentials -n secret-ns || {
  echo "Secret app-credentials not found in namespace secret-ns"
  exit 1
}

SECRET_TYPE=$(kubectl --context k3d-cluster get secret app-credentials -n secret-ns -o jsonpath='{.type}')
if [[ "$SECRET_TYPE" != "Opaque" ]]; then
  echo "Secret app-credentials has incorrect type. Expected 'Opaque', got '$SECRET_TYPE'"
  exit 1
fi

# Kiểm tra các keys tồn tại
USERNAME=$(kubectl --context k3d-cluster get secret app-credentials -n secret-ns -o jsonpath='{.data.username}')
if [[ -z "$USERNAME" ]]; then
  echo "Secret app-credentials missing 'username' key"
  exit 1
fi

PASSWORD=$(kubectl --context k3d-cluster get secret app-credentials -n secret-ns -o jsonpath='{.data.password}')
if [[ -z "$PASSWORD" ]]; then
  echo "Secret app-credentials missing 'password' key"
  exit 1
fi

API_KEY=$(kubectl --context k3d-cluster get secret app-credentials -n secret-ns -o jsonpath='{.data.api-key}')
if [[ -z "$API_KEY" ]]; then
  echo "Secret app-credentials missing 'api-key' key"
  exit 1
fi

echo "Q10 S1: Secret app-credentials keys validation successful"
exit 0
