#!/usr/bin/env bash
set -u
# Q17: "standard" is the only default StorageClass, no "local-fast", empty namespace sc-lab.
ctx=cka-c1
ns='sc-lab'
kc() { kubectl --context "$ctx" "$@"; }
k() { kubectl --context "$ctx" -n "$ns" "$@"; }
ga='storageclass.kubernetes.io/is-default-class'
beta='storageclass.beta.kubernetes.io/is-default-class'

kc create namespace "$ns" --dry-run=client -o yaml | kc apply -f - || exit 1
# Reset: Pods and PVCs first, so the provisioner deletes their volumes while the StorageClass still exists.
k delete pod --all --ignore-not-found=true --grace-period=1 --timeout=90s || exit 1
k delete pvc --all --ignore-not-found=true --timeout=90s || exit 1
end=$((SECONDS + 90))
while :; do
  pvs=$(kc get pv -o jsonpath='{range .items[?(@.spec.claimRef.namespace=="sc-lab")]}{.metadata.name}{"\n"}{end}' 2>/dev/null)
  [ -z "$pvs" ] && break
  if [ "$SECONDS" -ge "$end" ]; then
    printf '%s\n' "$pvs" | while read -r pv; do [ -n "$pv" ] && kc delete pv "$pv" --ignore-not-found=true --wait=false; done
    break
  fi
  sleep 3
done
kc delete storageclass local-fast --ignore-not-found=true || exit 1

if ! kc get storageclass standard >/dev/null 2>&1; then
  kc apply -f - <<'EOF' || exit 1
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: standard
provisioner: rancher.io/local-path
reclaimPolicy: Delete
volumeBindingMode: WaitForFirstConsumer
EOF
fi
kc annotate storageclass standard "$ga=true" --overwrite || exit 1
# Any other StorageClass marked as default (GA or beta annotation) loses the mark.
kc get storageclass -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' | while read -r sc; do
  [ -n "$sc" ] || continue
  [ "$sc" = standard ] && { kc annotate storageclass standard "$beta-" >/dev/null 2>&1; continue; }
  kc annotate storageclass "$sc" "$ga=false" --overwrite >/dev/null || exit 1
  kc annotate storageclass "$sc" "$beta-" >/dev/null 2>&1
done
kc get storageclass
exit 0
