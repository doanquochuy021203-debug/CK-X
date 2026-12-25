#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
cp=cka-c2-control-plane
ckx-node "$cp" < /tmp/exam-assets/scripts/cert-inventory.sh > /tmp/exam/.initial-certs
ckx-node "$cp" crictl ps -o json | jq -er '
  [.containers[] | select(.metadata.name | IN("etcd","kube-apiserver","kube-controller-manager","kube-scheduler")) |
   [.metadata.name,.id]] | select(length==4) | sort | .[] | @tsv' > /tmp/exam/.initial-components
k get --raw=/readyz
