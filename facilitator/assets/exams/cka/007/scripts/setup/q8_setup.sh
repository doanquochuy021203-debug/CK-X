#!/usr/bin/env bash
set -u
# Q8: ServiceAccount token kubeconfig with a resourceNames-scoped Role. Setup: ns ci with two ConfigMaps, no RBAC objects.
ctx=cka-c1
ns=ci
dir=/home/candidate/exam/8
mkdir -p "$dir" || exit 1
rm -f "$dir/deployer.kubeconfig"
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
# Remove every binding the candidate may have created for ServiceAccount ci/deployer (or to Role config-updater).
kubectl --context "$ctx" get rolebindings -A -o json 2>/dev/null | jq -r '.items[]
  | select(any((.subjects // [])[]; .kind == "ServiceAccount" and .name == "deployer" and (.namespace // "") == "ci")
      or (.metadata.namespace == "ci" and .roleRef.kind == "Role" and .roleRef.name == "config-updater"))
  | "\(.metadata.namespace) \(.metadata.name)"' | while read -r bns bname; do
  kubectl --context "$ctx" -n "$bns" delete rolebinding "$bname" --ignore-not-found=true
done
kubectl --context "$ctx" get clusterrolebindings -o json 2>/dev/null | jq -r '.items[]
  | select(any((.subjects // [])[]; .kind == "ServiceAccount" and .name == "deployer" and (.namespace // "") == "ci")) | .metadata.name' | while read -r bname; do
  kubectl --context "$ctx" delete clusterrolebinding "$bname" --ignore-not-found=true
done
kubectl --context "$ctx" -n "$ns" delete role config-updater --ignore-not-found=true || exit 1
# Token Secrets of deployer (the named one and any other), then the ServiceAccount itself.
kubectl --context "$ctx" -n "$ns" delete secret deployer-token --ignore-not-found=true || exit 1
kubectl --context "$ctx" -n "$ns" get secrets -o json 2>/dev/null | jq -r '.items[]
  | select(.type == "kubernetes.io/service-account-token" and (.metadata.annotations["kubernetes.io/service-account.name"] // "") == "deployer")
  | .metadata.name' | while read -r sname; do
  kubectl --context "$ctx" -n "$ns" delete secret "$sname" --ignore-not-found=true
done
kubectl --context "$ctx" -n "$ns" delete serviceaccount deployer --ignore-not-found=true || exit 1
# Recreate both ConfigMaps from scratch (drops annotations or data changed by an earlier attempt).
kubectl --context "$ctx" -n "$ns" delete configmap app-config other-config --ignore-not-found=true || exit 1
kubectl --context "$ctx" apply -f - <<'YAML' || exit 1
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
  namespace: ci
data:
  APP_MODE: staging
  FEATURE_FLAGS: "search=on,checkout=off"
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: other-config
  namespace: ci
data:
  DB_HOST: db.internal.ckx.local
  DB_POOL_SIZE: "20"
YAML
exit 0
