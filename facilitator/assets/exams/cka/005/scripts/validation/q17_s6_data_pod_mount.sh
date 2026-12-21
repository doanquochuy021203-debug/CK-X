#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
ready=$(kubectl --context "$context" -n "$namespace" get pod data-pod -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null) || exit 1
[ "$ready" = True ] || exit 1
kubectl --context "$context" -n "$namespace" get pod data-pod -o jsonpath='{range .spec.containers[*]}{range .volumeMounts[*]}{.name}:{.mountPath}{"\n"}{end}{end}' 2>/dev/null | grep -qx 'data:/data' || exit 1
kubectl --context "$context" -n "$namespace" get pod data-pod -o jsonpath='{range .spec.volumes[*]}{.name}:{.persistentVolumeClaim.claimName}{"\n"}{end}' 2>/dev/null | grep -qx 'data:data-claim'
