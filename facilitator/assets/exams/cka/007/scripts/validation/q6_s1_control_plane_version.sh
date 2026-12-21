#!/usr/bin/env bash
set -u
ctx=cka-c2
cp=cka-c2-control-plane
# kubeadm records the cluster version in ClusterConfiguration after a successful "kubeadm upgrade apply".
version=$(kubectl --context "$ctx" -n kube-system get configmap kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' 2>/dev/null | sed -n 's/^kubernetesVersion: *//p')
[ "$version" = v1.37.0 ] || { echo "kubeadm-config kubernetesVersion is '$version', not v1.37.0" >&2; exit 1; }
# The static control plane Pods on the control plane node run the v1.37.0 images.
for c in kube-apiserver kube-controller-manager kube-scheduler; do
  image=$(kubectl --context "$ctx" -n kube-system get pod "$c-$cp" -o jsonpath="{.spec.containers[?(@.name==\"$c\")].image}" 2>/dev/null)
  case "$image" in
    *"/$c:v1.37.0"|"$c:v1.37.0") ;;
    *) echo "$c image is '$image', not v1.37.0" >&2; exit 1 ;;
  esac
done
exit 0
