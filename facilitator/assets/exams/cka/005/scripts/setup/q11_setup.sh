#!/usr/bin/env bash
set -u
if kubectl --context cka-c3 -n kube-system get daemonset calico-node >/dev/null 2>&1; then exit 0; fi
mkdir -p /home/candidate/exam/11
cp /tmp/exam-assets/scripts/calico-c3.yaml /home/candidate/exam/11/calico.yaml
chmod 0644 /home/candidate/exam/11/calico.yaml
kubectl --context cka-c3 create namespace calico-repair --dry-run=client -o yaml | kubectl --context cka-c3 apply -f -
