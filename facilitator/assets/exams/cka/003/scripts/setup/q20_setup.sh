#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e
kubectl create namespace storage-expand --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f - <<'EOF'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: expandable-sc
provisioner: rancher.io/local-path
allowVolumeExpansion: false
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Delete
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: expand-pvc
  namespace: storage-expand
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: expandable-sc
  resources:
    requests:
      storage: 1Gi
---
apiVersion: v1
kind: Pod
metadata:
  name: expand-consumer
  namespace: storage-expand
spec:
  containers:
  - name: consumer
    image: busybox:1.36
    command: ["sh", "-c", "sleep 36000"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: expand-pvc
EOF
ready=0
for ((attempt=0; attempt<90; attempt++)); do
  if [[ $(kubectl get pvc expand-pvc -n storage-expand -o jsonpath='{.status.phase}' 2>/dev/null) == Bound ]]; then ready=1; break; fi
  sleep 2
done
[[ "$ready" == 1 ]] || { echo "PVC binding timed out after 180s" >&2; exit 1; }
