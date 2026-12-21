#!/usr/bin/env bash
set -u
available=$(kubectl --context cka-c1 -n smoke-app get deployment web -o jsonpath='{.status.availableReplicas}' 2>/dev/null) || exit 1
replicas=$(kubectl --context cka-c1 -n smoke-app get deployment web -o jsonpath='{.spec.replicas}' 2>/dev/null) || exit 1
image=$(kubectl --context cka-c1 -n smoke-app get deployment web -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null) || exit 1
[ "$available" = "2" ] && [ "$replicas" = "2" ] && [ "$image" = "nginx:1.27" ]
