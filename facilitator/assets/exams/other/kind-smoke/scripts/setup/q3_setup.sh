#!/usr/bin/env bash
set -u
kubectl --context cka-c2 delete namespace context-check --ignore-not-found=true
kubectl --context cka-c1 delete namespace context-check --ignore-not-found=true
exit 0
