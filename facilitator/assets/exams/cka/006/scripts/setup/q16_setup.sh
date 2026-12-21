#!/usr/bin/env bash
set -u
# Q16: local PV archive-pv (Retain, class manual, node cka-c1-worker) was bound to PVC archive-old,
# which is then deleted -> PV Released with a stale claimRef. PV uid and data marker go to kube-system/ckx-q16.
ctx=cka-c1
ns=storage-lab
node=cka-c1-worker
kc() { kubectl --context "$ctx" "$@"; }
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

kc create namespace "$ns" --dry-run=client -o yaml | kc apply -f - || exit 1
# Reset: Pods and PVCs of this namespace, then the PV itself.
k delete pod --all --ignore-not-found=true --grace-period=1 --timeout=90s || exit 1
k delete pvc --all --ignore-not-found=true --timeout=90s || exit 1
kc delete pv archive-pv --ignore-not-found=true --timeout=90s || exit 1

marker="ARCHIVE-MARKER-$(date +%s)-$RANDOM"
ckx-node "$node" "rm -rf /mnt/archive && mkdir -p /mnt/archive && printf 'quarterly report\n%s\n' '$marker' > /mnt/archive/report.txt && chmod 755 /mnt/archive && chmod 644 /mnt/archive/report.txt" || exit 1

kc apply -f - <<'EOF' || exit 1
apiVersion: v1
kind: PersistentVolume
metadata:
  name: archive-pv
  labels:
    app: archive
spec:
  capacity:
    storage: 1Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  volumeMode: Filesystem
  local:
    path: /mnt/archive
  nodeAffinity:
    required:
      nodeSelectorTerms:
        - matchExpressions:
            - key: kubernetes.io/hostname
              operator: In
              values:
                - cka-c1-worker
EOF
# No StorageClass object named "manual" exists, so binding is immediate (no consumer Pod needed).
k apply -f - <<'EOF' || exit 1
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: archive-old
  namespace: storage-lab
spec:
  storageClassName: manual
  volumeName: archive-pv
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 1Gi
EOF
end=$((SECONDS + 90))
until [ "$(k get pvc archive-old -o jsonpath='{.status.phase}' 2>/dev/null)" = Bound ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'archive-old did not bind' >&2; exit 1; }
  sleep 3
done
k delete pvc archive-old --timeout=90s || exit 1
end=$((SECONDS + 90))
until [ "$(kc get pv archive-pv -o jsonpath='{.status.phase}' 2>/dev/null)" = Released ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'archive-pv is not Released' >&2; exit 1; }
  sleep 3
done

uid=$(kc get pv archive-pv -o jsonpath='{.metadata.uid}') || exit 1
[ -n "$uid" ] || exit 1
kc -n kube-system create configmap ckx-q16 --from-literal=pvUid="$uid" --from-literal=marker="$marker" --dry-run=client -o yaml | kc apply -f - || exit 1
kc get pv archive-pv
exit 0
