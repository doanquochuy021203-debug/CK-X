#!/usr/bin/env bash
set -u
name=prod-webapp
ns=kustomize-lab
kubectl --context cka-c1 -n "$ns" get deployment "$name" >/dev/null 2>&1 || exit 1
replicas=$(kubectl --context cka-c1 -n "$ns" get deployment "$name" -o jsonpath='{.spec.replicas}') || exit 1
label=$(kubectl --context cka-c1 -n "$ns" get deployment "$name" -o jsonpath='{.metadata.labels.env}') || exit 1
podlabel=$(kubectl --context cka-c1 -n "$ns" get deployment "$name" -o jsonpath='{.spec.template.metadata.labels.env}') || exit 1
ready=$(kubectl --context cka-c1 -n "$ns" get deployment "$name" -o jsonpath='{.status.readyReplicas}') || exit 1
[ "$replicas" = "2" ] && [ "$label" = "prod" ] && [ "$podlabel" = "prod" ] && [ "$ready" = "2" ] && kubectl --context cka-c1 -n "$ns" get service prod-webapp >/dev/null 2>&1
