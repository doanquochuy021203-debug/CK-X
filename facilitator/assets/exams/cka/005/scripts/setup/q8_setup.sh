#!/usr/bin/env bash
set -u
kubectl --context cka-c1 create namespace rbac-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f - || exit 1
kubectl --context cka-c1 -n rbac-lab delete rolebinding deploy-bot-binding deploy-bot-pods-binding --ignore-not-found=true
kubectl --context cka-c1 -n rbac-lab delete role deploy-bot-role deploy-bot-pods --ignore-not-found=true
kubectl --context cka-c1 delete clusterrolebinding deploy-bot-node-viewer --ignore-not-found=true
kubectl --context cka-c1 delete clusterrole node-viewer --ignore-not-found=true
kubectl --context cka-c1 -n rbac-lab delete serviceaccount deploy-bot --ignore-not-found=true
exit 0
