#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
ckx-node "$node" sh -c 'mkdir -p /etc/kubernetes/.ckx-orig; if [ ! -f /etc/kubernetes/.ckx-orig/kube-scheduler.yaml ]; then cp /etc/kubernetes/manifests/kube-scheduler.yaml /etc/kubernetes/.ckx-orig/kube-scheduler.yaml; fi; cp /etc/kubernetes/.ckx-orig/kube-scheduler.yaml /etc/kubernetes/manifests/kube-scheduler.yaml' || exit 1
ckx-node "$node" sh -c 'sed -i "s#--kubeconfig=/etc/kubernetes/scheduler.conf#--kubeconfig=/etc/kubernetes/ckx-missing-scheduler.conf#" /etc/kubernetes/manifests/kube-scheduler.yaml && grep -q ckx-missing-scheduler.conf /etc/kubernetes/manifests/kube-scheduler.yaml' || exit 1
kubectl --context cka-c2 create namespace scheduling-repair --dry-run=client -o yaml | kubectl --context cka-c2 apply -f - || exit 1
kubectl --context cka-c2 -n scheduling-repair apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: unscheduled
spec:
  tolerations:
  - key: node-role.kubernetes.io/control-plane
    operator: Exists
    effect: NoSchedule
  containers:
  - name: pause
    image: registry.k8s.io/pause:3.10
EOF
