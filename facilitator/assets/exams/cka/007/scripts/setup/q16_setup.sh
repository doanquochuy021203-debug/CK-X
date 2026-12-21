#!/usr/bin/env bash
set -u
# Q16: empty namespace rwop-lab, no StorageClass single-writer. A re-run removes the candidate's Pods, PVCs,
# their dynamically provisioned PVs and the StorageClass.
ctx=cka-c1
ns=rwop-lab
kc() { kubectl --context "$ctx" "$@"; }
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

kc create namespace "$ns" --dry-run=client -o yaml | kc apply -f - || exit 1
# Reset: Pods and PVCs first, so local-path deletes their volumes while the StorageClass still exists.
k delete pod --all --ignore-not-found=true --grace-period=1 --timeout=90s || exit 1
k delete pvc --all --ignore-not-found=true --timeout=90s || exit 1
end=$((SECONDS + 90))
while :; do
  pvs=$(kc get pv -o jsonpath='{range .items[?(@.spec.claimRef.namespace=="rwop-lab")]}{.metadata.name}{"\n"}{end}' 2>/dev/null)
  [ -z "$pvs" ] && break
  if [ "$SECONDS" -ge "$end" ]; then
    printf '%s\n' "$pvs" | while read -r pv; do [ -n "$pv" ] && kc delete pv "$pv" --ignore-not-found=true --wait=false; done
    break
  fi
  sleep 3
done
kc delete storageclass single-writer --ignore-not-found=true || exit 1
kc get storageclass
exit 0
