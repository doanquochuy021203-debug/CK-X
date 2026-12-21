#!/usr/bin/env bash
set -u
# Release backup in backup-system is deployed from backup-operator-1.2.0 with the values of values-prod.yaml plus replicaCount=2,
# and the operator Deployment has 2 Ready replicas.
ctx=cka-c1
ns=backup-system
h() { helm --kube-context "$ctx" -n "$ns" "$@"; }
h list --filter '^backup$' -o json 2>/dev/null | jq -e 'any(.[]; .name == "backup" and .chart == "backup-operator-1.2.0" and .status == "deployed")' >/dev/null 2>&1 || { echo 'release backup-system/backup not deployed from backup-operator-1.2.0' >&2; exit 1; }
h get values backup -o json 2>/dev/null | jq -e '.replicaCount == 2 and .logLevel == "warn"
  and .storage.bucket == "s3://ckx-prod-backups" and .storage.region == "eu-central-1"' >/dev/null 2>&1 || { echo 'user-supplied values do not contain values-prod.yaml and replicaCount=2' >&2; exit 1; }
dep=backup-backup-operator
[ "$(kubectl --context "$ctx" -n "$ns" get configmap backup-backup-operator-config -o jsonpath='{.data.STORAGE_BUCKET}' 2>/dev/null)" = s3://ckx-prod-backups ] || exit 1
[ "$(kubectl --context "$ctx" -n "$ns" get deployment "$dep" -o jsonpath='{.spec.replicas}' 2>/dev/null)" = 2 ] || { echo "deployment $dep does not have 2 replicas" >&2; exit 1; }
kubectl --context "$ctx" -n "$ns" rollout status deployment/"$dep" --timeout=90s >/dev/null 2>&1 || { echo "deployment $dep not rolled out" >&2; exit 1; }
ready=$(kubectl --context "$ctx" -n "$ns" get deployment "$dep" -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "${ready:-0}" -eq 2 ]
