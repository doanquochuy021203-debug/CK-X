#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e
NODE=k3d-cluster-agent-0
kubectl get node "$NODE" >/dev/null
kubectl taint node "$NODE" ckx-q16=monitoring:NoSchedule --overwrite
kubectl delete daemonset monitoring-agent -n default --ignore-not-found=true
