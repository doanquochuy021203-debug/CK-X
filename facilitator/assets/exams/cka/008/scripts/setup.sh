#!/bin/bash
# This lab owns its five contexts. Independent clusters can prepare in parallel.
set -euo pipefail
cd /tmp/exam-assets/scripts
mkdir -p /tmp/exam vendor
for context in cka-c2 cka-c3 cka-c5; do
  cp=$context-control-plane
  if kubectl --context "$context" get node "$cp" -o json | jq -e 'any(.spec.taints[]?; .key=="node-role.kubernetes.io/control-plane")' >/dev/null; then
    kubectl --context "$context" taint node "$cp" node-role.kubernetes.io/control-plane-
  fi
done

# Never let a randomly allocated addon port pre-solve or block the fixed NodePort task.
while read -r ns svc index; do
  kubectl --context cka-c1 -n "$ns" patch svc "$svc" --type=json \
    -p "[{\"op\":\"remove\",\"path\":\"/spec/ports/$index/nodePort\"}]"
done < <(kubectl --context cka-c1 get svc -A -o json | jq -r '
  .items[] as $s | $s.spec.ports | to_entries[] | select(.value.nodePort==30080) |
  [$s.metadata.namespace,$s.metadata.name,.key] | @tsv')

# Stage pinned public manifests before exposing the lab. Check the exact upstream bytes.
fetch() {
  local url=$1 sha=$2 file=vendor/${1##*/}
  if ! echo "$sha  $file" | sha256sum -c --status; then
    curl --retry 3 --connect-timeout 10 --max-time 120 -fsSL "$url" -o "$file"
    echo "$sha  $file" | sha256sum -c
  fi
}
calico=https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests
fetch "$calico/operator-crds.yaml" bf24f4d32cbbfe2f8c418e88bcbe5699917c5aaa2e91161747a186e0731a74ba
fetch "$calico/tigera-operator.yaml" 45b60c303e2f00c94bf742fe198a83c435157cd7be3e064cae153afae6d54694
fetch "$calico/custom-resources.yaml" 4fb598a7fce1ad1f8bbfb9004f5efcdb835082e92e06323cb7b8ce60260ed891
fetch https://raw.githubusercontent.com/argoproj/argo-cd/v3.2.6/manifests/install.yaml 584d53e4155689b7ac7154f6e89206af8e9eae1db2e42784ca7d01bb122ceba8

# Provide release files only. Q18 installs both tools. Q26 starts with a real
# Docker Engine, leaving the node's original containerd and kubelet untouched.
ckx-node cka-c5-control-plane < runtime.sh
ckx-node cka-c5-worker2 < runtime.sh

prepare() {
  local id
  for id in "$@"; do
    echo "Preparing exercise $id"
    "setup/q${id}_setup.sh" || { echo "Exercise $id setup failed" >&2; return 1; }
  done
}
prepare 08 09 11 18 26 27 29 & nodes=$!
prepare 05 30 32 33 34 & services=$!
prepare 01 02 03 04 06 07 10 12 13 14 15 16 17 19 20 21 22 23 24 25 28 31 & workloads=$!
failed=0
for pid in "$nodes" "$services" "$workloads"; do wait "$pid" || failed=1; done
exit "$failed"
