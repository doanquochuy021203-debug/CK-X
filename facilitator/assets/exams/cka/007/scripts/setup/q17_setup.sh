#!/usr/bin/env bash
set -u
# Q17: static PV reports-pv (hostPath /mnt/reports on cka-c1-worker via required nodeAffinity, 1Gi, RWO, class manual,
# label tier=reports, Retain, summary.txt with a random marker). PVC reports-claim has 3 mistakes (2Gi, ReadWriteMany,
# selector tier=report) and stays Pending; Pod report-viewer is Pending. PV uid, PV spec hash and the marker are stored
# in kube-system/ckx-q17. A re-run deletes Pod/PVC and deletes + recreates the PV.
ctx=cka-c1
ns=reports-lab
node=cka-c1-worker
kc() { kubectl --context "$ctx" "$@"; }
k() { kubectl --context "$ctx" -n "$ns" "$@"; }
# Same expression in q17_s1_pvc_bound.sh: the PV fields the candidate must not change.
pvhash() {
  kc get pv reports-pv -o json | jq -S -c '{capacity: .spec.capacity, accessModes: .spec.accessModes, storageClassName: .spec.storageClassName, hostPath: .spec.hostPath, labels: .metadata.labels, nodeAffinity: .spec.nodeAffinity, reclaim: .spec.persistentVolumeReclaimPolicy, volumeMode: .spec.volumeMode}' | sha256sum | awk '{print $1}'
}

kc create namespace "$ns" --dry-run=client -o yaml | kc apply -f - || exit 1
# Reset: Pods, PVCs (pvc-protection waits for the Pods), then the PV.
k delete pod --all --ignore-not-found=true --grace-period=1 --timeout=90s || exit 1
k delete pvc --all --ignore-not-found=true --timeout=90s || exit 1
kc delete pv reports-pv --ignore-not-found=true --timeout=90s || exit 1
kc -n kube-system delete configmap ckx-q17 --ignore-not-found=true || exit 1

marker="REPORTS-MARKER-$(date +%s)-$RANDOM"
ckx-node "$node" "rm -rf /mnt/reports && mkdir -p /mnt/reports && printf 'weekly summary\n%s\n' '$marker' > /mnt/reports/summary.txt && chmod 755 /mnt/reports && chmod 644 /mnt/reports/summary.txt" || exit 1

kc apply -f - <<'EOF' || exit 1
apiVersion: v1
kind: PersistentVolume
metadata:
  name: reports-pv
  labels:
    tier: reports
spec:
  capacity:
    storage: 1Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  volumeMode: Filesystem
  hostPath:
    path: /mnt/reports
    type: Directory
  nodeAffinity:
    required:
      nodeSelectorTerms:
        - matchExpressions:
            - key: kubernetes.io/hostname
              operator: In
              values:
                - cka-c1-worker
EOF
end=$((SECONDS + 60))
until [ "$(kc get pv reports-pv -o jsonpath='{.status.phase}' 2>/dev/null)" = Available ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'reports-pv is not Available' >&2; exit 1; }
  sleep 2
done

k apply -f - <<'EOF' || exit 1
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: reports-claim
  namespace: reports-lab
spec:
  storageClassName: manual
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 2Gi
  selector:
    matchLabels:
      tier: report
---
apiVersion: v1
kind: Pod
metadata:
  name: report-viewer
  namespace: reports-lab
spec:
  containers:
    - name: viewer
      image: busybox:1.36
      command: ["sleep", "86400"]
      volumeMounts:
        - name: reports
          mountPath: /reports
  volumes:
    - name: reports
      persistentVolumeClaim:
        claimName: reports-claim
EOF

uid=$(kc get pv reports-pv -o jsonpath='{.metadata.uid}') || exit 1
[ -n "$uid" ] || exit 1
h=$(pvhash) || exit 1
[ -n "$h" ] || exit 1
kc -n kube-system create configmap ckx-q17 --from-literal=pvUid="$uid" --from-literal=pvSpecHash="$h" --from-literal=marker="$marker" --dry-run=client -o yaml | kc apply -f - || exit 1
sleep 5
kc get pv reports-pv
k get pvc,pod
exit 0
