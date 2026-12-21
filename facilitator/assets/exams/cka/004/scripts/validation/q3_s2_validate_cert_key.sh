#!/bin/bash
set -e

# Q3 S2: Kiểm tra Secret exam-tls có cả tls.crt và tls.key data fields

kubectl --context k3d-cluster get secret exam-tls -n tls-ns || {
  echo "Secret exam-tls not found in namespace tls-ns"
  exit 1
}

TLS_CRT=$(kubectl --context k3d-cluster get secret exam-tls -n tls-ns -o jsonpath='{.data.tls\.crt}')
if [[ -z "$TLS_CRT" ]]; then
  echo "Secret exam-tls missing 'tls.crt' data field"
  exit 1
fi

TLS_KEY=$(kubectl --context k3d-cluster get secret exam-tls -n tls-ns -o jsonpath='{.data.tls\.key}')
if [[ -z "$TLS_KEY" ]]; then
  echo "Secret exam-tls missing 'tls.key' data field"
  exit 1
fi

echo "Q3 S2: Secret exam-tls cert and key data validation successful"
exit 0
