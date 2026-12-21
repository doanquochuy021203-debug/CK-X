#!/bin/bash
set -e

# Q16 setup: Taint node a k3d agent worker với env=production:NoSchedule
# Tạo pod tainted-pod không có toleration → sẽ ở trạng thái Pending

kubectl --context k3d-cluster create namespace taint-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Taint node (bỏ qua lỗi nếu node chưa sẵn sàng)
TARGET_NODE=$(kubectl --context k3d-cluster get nodes -o name | sed 's|node/||' | grep -- '-agent-' | head -n 1)
if [[ -z "$TARGET_NODE" ]]; then
  echo "Q16 requires at least one k3d agent node (workerNodes >= 1)" >&2
  exit 1
fi
kubectl --context k3d-cluster label node "$TARGET_NODE" cka004-taint-target=true --overwrite
kubectl --context k3d-cluster taint node "$TARGET_NODE" env=production:NoSchedule --overwrite

# Tạo pod không có toleration → sẽ Pending trên node đó
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: tainted-pod
  namespace: taint-ns
spec:
  nodeSelector:
    cka004-taint-target: "true"
  containers:
  - name: nginx
    image: nginx:1.25
EOF

echo "Setup completed for Question 16"
exit 0
