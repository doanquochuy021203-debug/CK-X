#!/usr/bin/env bash
set -u
kubectl --context cka-c1 create namespace smoke-app --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 -n smoke-app delete deployment web --ignore-not-found=true
exit 0
