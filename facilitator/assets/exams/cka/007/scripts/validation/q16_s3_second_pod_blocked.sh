#!/usr/bin/env bash
set -u
# Q16 s3: with ledger-data (RWOP) Bound and writer Ready, a second Pod that uses the same PVC stays Pending because the
# scheduler rejects it (ReadWriteOncePod already in use). The probe Pod has no nodeName (nodeName bypasses the
# scheduler and the RWOP check); the PV node affinity decides the node. Probe Pod is deleted on exit.
ns=rwop-lab
k() { kubectl --context cka-c1 -n "$ns" "$@"; }
# Positive precondition (fails on the untouched exam).
modes=$(k get pvc ledger-data -o jsonpath='{.status.phase}|{.spec.accessModes[*]}' 2>/dev/null) || { echo 'PVC ledger-data not found' >&2; exit 1; }
[ "$modes" = 'Bound|ReadWriteOncePod' ] || { echo "PVC ledger-data is '$modes'" >&2; exit 1; }
k wait --for=condition=Ready pod/writer --timeout=60s >/dev/null 2>&1 || { echo 'Pod writer not Ready' >&2; exit 1; }

probe="ckx-v-16-$$-$RANDOM"
trap 'kubectl --context cka-c1 -n rwop-lab delete pod "$probe" --ignore-not-found=true --grace-period=0 --wait=false >/dev/null 2>&1' EXIT
k apply -f - >/dev/null <<EOF || { echo 'cannot create probe Pod' >&2; exit 1; }
apiVersion: v1
kind: Pod
metadata:
  name: ${probe}
  namespace: ${ns}
  labels:
    app: ckx-validator
spec:
  terminationGracePeriodSeconds: 0
  containers:
    - name: probe
      image: busybox:1.36
      command: ["sleep", "3600"]
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: ledger-data
EOF
end=$((SECONDS + 45))
while :; do
  s=$(k get pod "$probe" -o jsonpath='{.spec.nodeName}|{.status.phase}|{.status.conditions[?(@.type=="PodScheduled")].status}|{.status.conditions[?(@.type=="PodScheduled")].reason}|{.status.conditions[?(@.type=="PodScheduled")].message}' 2>/dev/null)
  IFS='|' read -r node phase sched reason message <<<"$s"
  if [ -n "$node" ] || [ "$phase" = Running ]; then
    echo "second Pod was scheduled to '$node' (phase $phase): the PVC does not block a second consumer" >&2; exit 1
  fi
  if [ "$sched" = False ] && [ "$reason" = Unschedulable ] && printf '%s' "$message" | grep -q 'ReadWriteOncePod'; then
    exit 0
  fi
  if k get events --field-selector "involvedObject.name=$probe,reason=FailedScheduling" -o jsonpath='{range .items[*]}{.message}{"\n"}{end}' 2>/dev/null | grep -q 'ReadWriteOncePod'; then
    [ -z "$(k get pod "$probe" -o jsonpath='{.spec.nodeName}' 2>/dev/null)" ] && exit 0
  fi
  [ "$SECONDS" -lt "$end" ] || { echo "second Pod not rejected with a ReadWriteOncePod reason: $s" >&2; exit 1; }
  sleep 3
done
