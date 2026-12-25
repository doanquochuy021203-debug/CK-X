#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c3 27

[[ -s "$work/pod-cidr.txt" ]]
expected=$(k -n kube-system get cm kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' \
  | awk '/podSubnet:/ {print $2; exit}')
[[ -n "$expected" ]]
actual=$(xargs < "$work/pod-cidr.txt")
[[ "$actual" == "$expected" ]]
