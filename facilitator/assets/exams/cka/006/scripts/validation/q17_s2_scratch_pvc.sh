#!/usr/bin/env bash
set -u
# Q17 s2: PVC scratch got storageClassName local-fast (from the default) and is Bound.
k() { kubectl --context cka-c1 -n sc-lab "$@"; }
spec=$(k get pvc scratch -o jsonpath='{.spec.storageClassName}|{.spec.accessModes[0]}|{.spec.resources.requests.storage}' 2>/dev/null) || { echo 'PVC scratch not found' >&2; exit 1; }
[ "$spec" = 'local-fast|ReadWriteOnce|64Mi' ] || { echo "PVC scratch is '$spec'" >&2; exit 1; }
end=$((SECONDS + 60))
until [ "$(k get pvc scratch -o jsonpath='{.status.phase}' 2>/dev/null)" = Bound ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'PVC scratch not Bound' >&2; exit 1; }
  sleep 3
done
exit 0
