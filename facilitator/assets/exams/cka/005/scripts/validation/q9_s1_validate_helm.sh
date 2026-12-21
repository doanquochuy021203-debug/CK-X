#!/usr/bin/env bash
set -u
helm --kube-context cka-c1 -n helm-lab status web >/dev/null 2>&1 || exit 1
replicas=$(kubectl --context cka-c1 -n helm-lab get deployment web -o jsonpath='{.spec.replicas}' 2>/dev/null) || exit 1
image=$(kubectl --context cka-c1 -n helm-lab get deployment web -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null) || exit 1
ready=$(kubectl --context cka-c1 -n helm-lab get deployment web -o jsonpath='{.status.readyReplicas}' 2>/dev/null) || exit 1
values=$(helm --kube-context cka-c1 -n helm-lab get values web -o json 2>/dev/null) || exit 1
[ "$replicas" = "3" ] && [ "$ready" = "3" ] && [ "$image" = "nginx:1.27" ] && printf '%s' "$values" | grep -Eq '"replicaCount"[[:space:]]*:[[:space:]]*3' && printf '%s' "$values" | grep -Fq '1.27'
