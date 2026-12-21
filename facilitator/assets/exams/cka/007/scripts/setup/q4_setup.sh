#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=ingest-lab
dir=/home/candidate/exam/4
k() { kubectl --context "$ctx" "$@"; }
mkdir -p "$dir" && rm -f "$dir/uploader-previous.log" "$dir/parser-errors.txt"
k create namespace "$ns" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
# Re-run: recreate the Pods so logs and restart counts start again.
k -n "$ns" delete pod ingest-a ingest-b ingest-c --ignore-not-found=true --wait=true --timeout=60s >/dev/null 2>&1 || true
# parser: one line every 2 s with a UTC timestamp, the Pod name and a sequence number; every 4th line is an ERROR.
# uploader (ingest-b only): prints one failure line with an attempt counter kept on an emptyDir, then exits 1,
# so it restarts forever (CrashLoopBackOff) and attempt N is printed by the N-th instance of the container.
for p in a b c; do
  pod="ingest-$p"
  uploader=""
  volumes=""
  if [ "$p" = b ]; then
    uploader=$(cat <<'YAML'
  - name: uploader
    image: busybox:1.36
    imagePullPolicy: IfNotPresent
    env:
    - name: POD_NAME
      valueFrom: {fieldRef: {fieldPath: metadata.name}}
    command:
    - sh
    - -c
    - |
      n=$(cat /state/attempts 2>/dev/null || echo 0)
      n=$((n+1))
      echo "$n" > /state/attempts
      echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $POD_NAME upload failed: token expired (attempt $n)"
      sleep 5
      exit 1
    resources:
      requests: {cpu: 5m, memory: 8Mi}
    volumeMounts:
    - name: state
      mountPath: /state
YAML
)
    volumes=$(cat <<'YAML'
  volumes:
  - name: state
    emptyDir: {}
YAML
)
  fi
  cat <<YAML | k apply -f - >/dev/null || exit 1
apiVersion: v1
kind: Pod
metadata:
  name: $pod
  namespace: $ns
  labels: {app: ingest}
spec:
  restartPolicy: Always
  terminationGracePeriodSeconds: 1
  containers:
  - name: parser
    image: busybox:1.36
    imagePullPolicy: IfNotPresent
    env:
    - name: POD_NAME
      valueFrom: {fieldRef: {fieldPath: metadata.name}}
    command:
    - sh
    - -c
    - |
      i=0
      while true; do
        i=\$((i+1))
        ts=\$(date -u +%Y-%m-%dT%H:%M:%SZ)
        if [ \$((i % 4)) -eq 0 ]; then
          echo "\$ts \$POD_NAME ERROR seq=\$i batch rejected: schema mismatch"
        else
          echo "\$ts \$POD_NAME INFO seq=\$i batch parsed"
        fi
        sleep 2
      done
    resources:
      requests: {cpu: 5m, memory: 8Mi}
$uploader
$volumes
YAML
done
k -n "$ns" wait --for=condition=Ready pod/ingest-a pod/ingest-c --timeout=120s >/dev/null 2>&1 || echo "warning: ingest-a/ingest-c not Ready" >&2
# Wait (bounded) until the uploader has restarted at least once, so a previous instance exists.
rc=0
for _ in $(seq 1 30); do
  rc=$(k -n "$ns" get pod ingest-b -o jsonpath='{.status.containerStatuses[?(@.name=="uploader")].restartCount}' 2>/dev/null)
  [ "${rc:-0}" -ge 1 ] 2>/dev/null && break
  sleep 3
done
[ "${rc:-0}" -ge 1 ] 2>/dev/null || echo "warning: uploader of ingest-b has not restarted yet" >&2
exit 0
