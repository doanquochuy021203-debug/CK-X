#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
phase=$(kubectl --context "$context" -n "$namespace" get pvc data-claim -o jsonpath='{.status.phase}' 2>/dev/null) || exit 1
[ "$phase" = Bound ] || exit 1
actual=$(kubectl --context "$context" -n "$namespace" get pvc data-claim -o jsonpath='{.spec.accessModes[0]}|{.spec.storageClassName}' 2>/dev/null) || exit 1
[ "$actual" = 'ReadWriteOnce|retain-wait' ]
