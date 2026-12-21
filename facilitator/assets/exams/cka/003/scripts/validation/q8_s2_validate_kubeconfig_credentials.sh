#!/bin/bash
set -e

FILE=/tmp/exam/dev-user.kubeconfig
SRC=/home/candidate/.kube/kubeconfig

[[ -s "$FILE" ]] || { echo "Kubeconfig file missing or empty: $FILE" >&2; exit 1; }

CUR_CTX=$(command kubectl config view --kubeconfig="$FILE" -o jsonpath='{.current-context}')
[[ "$CUR_CTX" == "dev-user-context" ]] || { echo "Expected current-context 'dev-user-context', got '$CUR_CTX'" >&2; exit 1; }

CTX_USER=$(command kubectl config view --kubeconfig="$FILE" -o jsonpath='{.contexts[?(@.name=="dev-user-context")].context.user}')
[[ "$CTX_USER" == "dev-user" ]] || { echo "Expected context user 'dev-user', got '$CTX_USER'" >&2; exit 1; }

SRC_CLUSTER=$(command kubectl config view --kubeconfig="$SRC" -o jsonpath='{.contexts[?(@.name=="k3d-cluster")].context.cluster}')
[[ -n "$SRC_CLUSTER" ]] || SRC_CLUSTER=$(command kubectl config view --kubeconfig="$SRC" -o jsonpath='{.contexts[0].context.cluster}')
OUT_CLUSTER=$(command kubectl config view --kubeconfig="$FILE" -o jsonpath='{.contexts[?(@.name=="dev-user-context")].context.cluster}')
[[ -n "$SRC_CLUSTER" && "$OUT_CLUSTER" == "$SRC_CLUSTER" ]] || {
  echo "Expected context cluster '$SRC_CLUSTER', got '$OUT_CLUSTER'" >&2
  exit 1
}

SRC_SERVER=$(command kubectl config view --kubeconfig="$SRC" -o jsonpath='{.clusters[?(@.name=="k3d-cluster")].cluster.server}')
SRC_CA=$(command kubectl config view --raw --kubeconfig="$SRC" -o jsonpath='{.clusters[?(@.name=="k3d-cluster")].cluster.certificate-authority-data}')
OUT_SERVER=$(command kubectl config view --kubeconfig="$FILE" -o jsonpath='{.clusters[?(@.name=="k3d-cluster")].cluster.server}')
OUT_CA=$(command kubectl config view --raw --kubeconfig="$FILE" -o jsonpath='{.clusters[?(@.name=="k3d-cluster")].cluster.certificate-authority-data}')
[[ -n "$SRC_SERVER" && "$SRC_SERVER" == "$OUT_SERVER" && -n "$SRC_CA" && "$SRC_CA" == "$OUT_CA" ]] || {
  echo "Output cluster server or CA does not match source k3d-cluster" >&2
  exit 1
}

CERT_DATA=$(command kubectl config view --raw --kubeconfig="$FILE" -o jsonpath='{.users[?(@.name=="dev-user")].user.client-certificate-data}')
KEY_DATA=$(command kubectl config view --raw --kubeconfig="$FILE" -o jsonpath='{.users[?(@.name=="dev-user")].user.client-key-data}')
[[ -n "$CERT_DATA" && -n "$KEY_DATA" ]] || {
  echo "Missing client-certificate-data or client-key-data for user dev-user" >&2
  exit 1
}

echo "Kubeconfig credentials and context validated successfully"
exit 0
