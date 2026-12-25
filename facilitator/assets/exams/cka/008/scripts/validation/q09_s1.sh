#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 09
cp=cka-c2-control-plane
version=$(k -n kube-system get configmap kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' 2>/dev/null | sed -n 's/^[[:space:]]*kubernetesVersion:[[:space:]]*//p' | head -n 1 | tr -d "\"' \r" || true)
[ "$version" = "v1.37.0" ] || { echo "kubeadm-config kubernetesVersion is '${version:-missing}', not v1.37.0" >&2; exit 1; }
for c in kube-apiserver kube-controller-manager kube-scheduler; do
  pod_json=$(k -n kube-system get pod "$c-$cp" -o json 2>/dev/null) || { echo "missing static pod $c-$cp" >&2; exit 1; }
  echo "$pod_json" | jq -e --arg c "$c" '
    any(.spec.containers[]; .name == $c and (.image | endswith("/" + $c + ":v1.37.0") or . == ($c + ":v1.37.0"))) and
    any(.status.conditions[]?; .type == "Ready" and .status == "True")
  ' >/dev/null || { echo "$c-$cp is not Ready on v1.37.0" >&2; exit 1; }
done
