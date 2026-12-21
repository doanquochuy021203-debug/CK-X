#!/usr/bin/env bash
set -u
# The BackupPolicy CRD from the chart crds/ directory is installed and Established, next to the installed release.
ctx=cka-c1
crd=backuppolicies.backup.ckx.io
# Pairing: the release must exist (Helm installs crds/ on install), so the untouched exam fails here.
helm --kube-context "$ctx" -n backup-system list --filter '^backup$' -o json 2>/dev/null | jq -e 'any(.[]; .name == "backup" and .chart == "backup-operator-1.2.0")' >/dev/null 2>&1 || { echo 'release backup-system/backup missing' >&2; exit 1; }
[ "$(kubectl --context "$ctx" get crd "$crd" -o jsonpath='{.metadata.labels.app\.kubernetes\.io/part-of}' 2>/dev/null)" = backup-operator ] || { echo "CRD $crd missing or not from the chart" >&2; exit 1; }
[ "$(kubectl --context "$ctx" get crd "$crd" -o jsonpath='{.spec.group}/{.spec.names.kind}/{.spec.scope}' 2>/dev/null)" = backup.ckx.io/BackupPolicy/Namespaced ] || exit 1
# The schema of the chart is unchanged (retention.days limited to 1..30, schedule required).
[ "$(kubectl --context "$ctx" get crd "$crd" -o jsonpath='{.spec.versions[0].schema.openAPIV3Schema.properties.spec.properties.retention.properties.days.maximum}' 2>/dev/null)" = 30 ] || exit 1
kubectl --context "$ctx" get crd "$crd" -o jsonpath='{.spec.versions[0].schema.openAPIV3Schema.properties.spec.required}' 2>/dev/null | grep -q schedule || exit 1
kubectl --context "$ctx" wait --for=condition=Established crd/"$crd" --timeout=30s >/dev/null 2>&1
