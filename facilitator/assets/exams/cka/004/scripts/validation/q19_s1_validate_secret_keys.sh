#!/bin/bash
set -e

# Q19 S1: Kiểm tra Secret db-config tồn tại với các keys đúng

kubectl --context k3d-cluster get secret db-config -n secret-env-ns || {
  echo "Secret db-config not found in namespace secret-env-ns"
  exit 1
}

# Kiểm tra các keys
for KEY in DB_HOST DB_PORT DB_NAME DB_USER DB_PASS; do
  VALUE=$(kubectl --context k3d-cluster get secret db-config -n secret-env-ns -o jsonpath="{.data.${KEY}}")
  if [[ -z "$VALUE" ]]; then
    echo "Secret db-config missing key '$KEY'"
    exit 1
  fi
done

echo "Q19 S1: Secret db-config keys validation successful"
exit 0
