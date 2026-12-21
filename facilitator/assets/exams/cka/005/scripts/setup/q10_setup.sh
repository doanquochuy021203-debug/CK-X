#!/usr/bin/env bash
set -u
kubectl --context cka-c1 create namespace crd-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f - || exit 1
kubectl --context cka-c1 create namespace widget-system --dry-run=client -o yaml | kubectl --context cka-c1 apply -f - || exit 1
mkdir -p /home/candidate/exam/10
kubectl --context cka-c1 delete widget w1 -n crd-lab --ignore-not-found=true
kubectl --context cka-c1 delete crd widgets.demo.ckx.io --ignore-not-found=true
kubectl --context cka-c1 delete deployment widget-operator -n widget-system --ignore-not-found=true
kubectl --context cka-c1 delete crd gadgets.operator.ckx.io gizmos.operator.ckx.io sprockets.operator.ckx.io --ignore-not-found=true
kubectl --context cka-c1 apply -f /tmp/exam-assets/scripts/crds/operator-crds.yaml || exit 1
kubectl --context cka-c1 apply -f /tmp/exam-assets/scripts/crds/operator-deployment.yaml || exit 1
cp /tmp/exam-assets/scripts/crds/widget-crd.yaml /home/candidate/exam/10/widget-crd.yaml || exit 1
rm -f /home/candidate/exam/10/operator-crds.txt
exit 0
