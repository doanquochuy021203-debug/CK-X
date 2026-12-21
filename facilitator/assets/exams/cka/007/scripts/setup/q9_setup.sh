#!/usr/bin/env bash
set -u
# Q9: install chart backup-operator 1.2.0 (CRD in crds/) and create a BackupPolicy. Setup: files only, nothing installed.
ctx=cka-c1
dir=/home/candidate/exam/9
crd=backuppolicies.backup.ckx.io
mkdir -p "$dir" || exit 1
cp /tmp/exam-assets/scripts/q9/backup-operator-1.2.0.tgz /tmp/exam-assets/scripts/q9/values-prod.yaml "$dir/" || exit 1
kubectl --context "$ctx" create namespace apps --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
# Reset: uninstall release backup from every namespace, then remove its namespace, the CRD and every BackupPolicy.
helm --kube-context "$ctx" list -A --filter '^backup$' -o json 2>/dev/null | jq -r '.[].namespace' | while read -r rns; do
  helm --kube-context "$ctx" -n "$rns" uninstall backup --wait --timeout 120s >/dev/null 2>&1 || true
done
kubectl --context "$ctx" -n apps delete backuppolicies.backup.ckx.io --all --ignore-not-found=true >/dev/null 2>&1 || true
kubectl --context "$ctx" delete crd "$crd" --ignore-not-found=true --wait=true --timeout=90s >/dev/null 2>&1 || true
kubectl --context "$ctx" delete namespace backup-system --ignore-not-found=true --wait=true --timeout=120s >/dev/null 2>&1 || true
if kubectl --context "$ctx" get crd "$crd" >/dev/null 2>&1; then
  echo "warning: CRD $crd still present" >&2
fi
if kubectl --context "$ctx" get namespace backup-system >/dev/null 2>&1; then
  echo "warning: namespace backup-system still present" >&2
fi
exit 0
