#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
mkdir -p /home/candidate/exam/17
kubectl --context "$context" create namespace "$namespace" --dry-run=client -o yaml | kubectl --context "$context" apply -f - || exit 1
kubectl --context "$context" -n "$namespace" delete deployment batch-job --ignore-not-found=true || exit 1
kubectl --context "$context" -n "$namespace" delete pod data-pod --ignore-not-found=true || exit 1
kubectl --context "$context" -n "$namespace" delete pvc data-claim --ignore-not-found=true || exit 1
kubectl --context "$context" get pv -o jsonpath='{range .items[?(@.spec.claimRef.namespace=="stateful-lab")]}{.metadata.name}{"\n"}{end}' 2>/dev/null | while read -r pv; do kubectl --context "$context" delete pv "$pv" --ignore-not-found=true; done
kubectl --context "$context" delete storageclass retain-wait --ignore-not-found=true || exit 1
kubectl --context "$context" label node cka-c1-worker disk=ssd --overwrite || exit 1
kubectl --context "$context" label node cka-c1-worker2 disk=hdd --overwrite || exit 1
kubectl --context "$context" taint node cka-c1-worker2 dedicated=batch:NoSchedule --overwrite || exit 1
kubectl --context "$context" -n "$namespace" create configmap app-config --from-literal=APP_MODE=batch --dry-run=client -o yaml | kubectl --context "$context" apply -f - || exit 1
kubectl --context "$context" -n "$namespace" create secret generic app-secret --from-literal=token=ckx-secret-value --dry-run=client -o yaml | kubectl --context "$context" apply -f - || exit 1
exit 0
