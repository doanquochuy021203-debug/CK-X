#!/bin/bash
set -e

# Q1 S1: Kiểm tra ClusterRole resource-viewer tồn tại với verbs đúng

kubectl --context k3d-cluster get clusterrole resource-viewer || {
  echo "ClusterRole resource-viewer not found"
  exit 1
}

# Kiểm tra resources bao gồm nodes, namespaces, pods
RULES=$(kubectl --context k3d-cluster get clusterrole resource-viewer -o jsonpath='{.rules[*].resources}')
if ! echo "$RULES" | grep -q "nodes"; then
  echo "ClusterRole resource-viewer missing 'nodes' resource"
  exit 1
fi
if ! echo "$RULES" | grep -q "namespaces"; then
  echo "ClusterRole resource-viewer missing 'namespaces' resource"
  exit 1
fi
if ! echo "$RULES" | grep -q "pods"; then
  echo "ClusterRole resource-viewer missing 'pods' resource"
  exit 1
fi

# Kiểm tra verbs: get, list, watch
VERBS=$(kubectl --context k3d-cluster get clusterrole resource-viewer -o jsonpath='{.rules[*].verbs}')
if ! echo "$VERBS" | grep -q "get"; then
  echo "ClusterRole resource-viewer missing verb 'get'"
  exit 1
fi
if ! echo "$VERBS" | grep -q "list"; then
  echo "ClusterRole resource-viewer missing verb 'list'"
  exit 1
fi
if ! echo "$VERBS" | grep -q "watch"; then
  echo "ClusterRole resource-viewer missing verb 'watch'"
  exit 1
fi

if [[ "$(kubectl --context k3d-cluster auth can-i list nodes --as=cluster-viewer)" != "yes" ]] ||  [[ "$(kubectl --context k3d-cluster auth can-i get pods --as=cluster-viewer -n default)" != "yes" ]] ||  [[ "$(kubectl --context k3d-cluster auth can-i delete pods --as=cluster-viewer -n default)" != "no" ]]; then
  echo "cluster-viewer must be allowed to list nodes/get pods and denied delete pods"
  exit 1
fi

echo "Q1 S1: ClusterRole permissions and effective access validated"
exit 0
