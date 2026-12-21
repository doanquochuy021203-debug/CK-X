#!/bin/bash
set -e

# Q19 S2: Kiểm tra Pod db-app dùng envFrom để inject all keys từ secret db-config

kubectl --context k3d-cluster get pod db-app -n secret-env-ns || {
  echo "Pod db-app not found in namespace secret-env-ns"
  exit 1
}

# Kiểm tra envFrom tồn tại
ENV_FROM=$(kubectl --context k3d-cluster get pod db-app -n secret-env-ns -o jsonpath='{.spec.containers[0].envFrom}')
if [[ -z "$ENV_FROM" ]] || [[ "$ENV_FROM" == "null" ]]; then
  echo "Pod db-app does not use envFrom"
  exit 1
fi

# Kiểm tra envFrom trỏ đến secret db-config
SECRET_REF=$(kubectl --context k3d-cluster get pod db-app -n secret-env-ns -o jsonpath='{.spec.containers[0].envFrom[*].secretRef.name}')
if ! echo "$SECRET_REF" | grep -q "db-config"; then
  echo "Pod db-app envFrom does not reference secret 'db-config'. Got: $SECRET_REF"
  exit 1
fi

kubectl --context k3d-cluster exec -n secret-env-ns db-app -- sh -c 'test "$DB_HOST" = mysql.internal && test "$DB_PORT" = 3306 && test "$DB_NAME" = appdb && test "$DB_USER" = appuser && test "$DB_PASS" = dbpassword123'

echo "Q19 S2: Secret values validated in the running pod environment"
exit 0
