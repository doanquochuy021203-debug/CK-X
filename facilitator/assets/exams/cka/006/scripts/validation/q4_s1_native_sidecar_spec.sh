#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=logging-lab
deploy=$(kubectl --context "$ctx" -n "$ns" get deployment ledger-app -o json 2>/dev/null) || exit 1
orig=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q4 -o jsonpath='{.data.containers}' 2>/dev/null) || exit 1
[ -n "$orig" ] || exit 1
# Native sidecar: an init container log-shipper with restartPolicy Always, busybox:1.36, mounting the volume logs.
printf '%s' "$deploy" | jq -e '[(.spec.template.spec.initContainers // [])[] | select(.name == "log-shipper" and .restartPolicy == "Always" and .image == "busybox:1.36" and any((.volumeMounts // [])[]; .name == "logs"))] | length == 1' >/dev/null 2>&1 || exit 1
printf '%s' "$deploy" | jq -e 'any((.spec.template.spec.volumes // [])[]; .name == "logs" and .emptyDir != null)' >/dev/null 2>&1 || exit 1
# The regular containers (only "app") must be exactly what setup created.
cur=$(printf '%s' "$deploy" | jq -S -c '.spec.template.spec.containers') || exit 1
want=$(printf '%s' "$orig" | jq -S -c '.') || exit 1
[ "$cur" = "$want" ]
