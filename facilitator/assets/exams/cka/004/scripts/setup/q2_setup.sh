#!/bin/bash
set -e

# Q2 setup: Tạo 2 base ClusterRole với label aggregate-to-combined=true

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: base-pod-reader
  labels:
    rbac.example.com/aggregate-to-combined: "true"
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list", "watch"]
EOF

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: base-secret-reader
  labels:
    rbac.example.com/aggregate-to-combined: "true"
rules:
- apiGroups: [""]
  resources: ["secrets"]
  verbs: ["get", "list"]
EOF

echo "Setup completed for Question 2"
exit 0
