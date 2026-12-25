#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
fresh data
k delete pv db-share --ignore-not-found --timeout=60s
k delete storageclass fast-rwx --ignore-not-found
k apply -f - <<'YAML'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata: {name: fast-rwx}
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
---
apiVersion: v1
kind: PersistentVolume
metadata: {name: db-share}
spec:
  capacity: {storage: 5Gi}
  accessModes: [ReadWriteMany]
  storageClassName: fast-rwx
  persistentVolumeReclaimPolicy: Retain
  hostPath: {path: /var/local/ckx/db-share, type: DirectoryOrCreate}
  nodeAffinity:
    required:
      nodeSelectorTerms:
      - matchExpressions:
        - {key: kubernetes.io/hostname, operator: In, values: [cka-c1-worker]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: db-app, namespace: data}
spec:
  replicas: 2
  selector: {matchLabels: {app: db-app}}
  template:
    metadata: {labels: {app: db-app}}
    spec:
      terminationGracePeriodSeconds: 1
      containers: [{name: app, image: 'busybox:1.36', command: [sleep, '86400']}]
YAML
k -n data rollout status deployment/db-app --timeout=120s
