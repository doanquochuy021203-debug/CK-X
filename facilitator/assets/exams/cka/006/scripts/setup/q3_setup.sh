#!/usr/bin/env bash
set -u
ctx=cka-c1
worker=cka-c1-worker
dir=/home/candidate/exam/3
mkdir -p "$dir" && rm -f "$dir/top-memory.txt" "$dir/top-cpu.txt"
for ns in metrics-a metrics-b; do
  kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
done
kubectl --context "$ctx" -n metrics-a delete pod report-1 report-2 --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n metrics-b delete pod etl-1 etl-2 cache-warmer --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
# All pods are pinned to cka-c1-worker (cka-c1-worker2 is reserved by Q9's NoExecute taint).
# Memory holders write into a memory-backed emptyDir (tmpfs): the pages are charged to the memory cgroup of
# the container that wrote them, so metrics-server reports them in that container's working set, and they stay
# there while the container sleeps. cache-warmer holds more memory but is not labelled team=analytics.
cat <<YAML | kubectl --context "$ctx" apply -f - || exit 1
apiVersion: v1
kind: Pod
metadata:
  name: report-1
  namespace: metrics-a
  labels: {team: analytics, app: report}
spec:
  nodeSelector: {kubernetes.io/hostname: $worker}
  terminationGracePeriodSeconds: 1
  containers:
  - name: spinner
    image: busybox:1.36
    command: [sh, -c, 'while true; do :; done']
    resources:
      requests: {cpu: 50m, memory: 8Mi}
      limits: {cpu: 400m, memory: 32Mi}
  - name: notifier
    image: busybox:1.36
    command: [sh, -c, 'sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 8Mi}
---
apiVersion: v1
kind: Pod
metadata:
  name: report-2
  namespace: metrics-a
  labels: {team: analytics, app: report}
spec:
  nodeSelector: {kubernetes.io/hostname: $worker}
  terminationGracePeriodSeconds: 1
  containers:
  - name: renderer
    image: busybox:1.36
    command: [sh, -c, 'sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 8Mi}
  - name: buffer
    image: busybox:1.36
    command: [sh, -c, 'dd if=/dev/zero of=/buf/blob bs=1M count=24 2>/dev/null; sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 32Mi}
      limits: {memory: 64Mi}
    volumeMounts: [{name: buf, mountPath: /buf}]
  - name: notifier
    image: busybox:1.36
    command: [sh, -c, 'sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 8Mi}
  volumes:
  - name: buf
    emptyDir: {medium: Memory, sizeLimit: 40Mi}
---
apiVersion: v1
kind: Pod
metadata:
  name: etl-1
  namespace: metrics-b
  labels: {team: analytics, app: etl}
spec:
  nodeSelector: {kubernetes.io/hostname: $worker}
  terminationGracePeriodSeconds: 1
  containers:
  - name: extractor
    image: busybox:1.36
    command: [sh, -c, 'dd if=/dev/zero of=/stage/blob bs=1M count=30 2>/dev/null; sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 40Mi}
      limits: {memory: 64Mi}
    volumeMounts: [{name: stage, mountPath: /stage}]
  - name: loader
    image: busybox:1.36
    command: [sh, -c, 'sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 8Mi}
  volumes:
  - name: stage
    emptyDir: {medium: Memory, sizeLimit: 40Mi}
---
apiVersion: v1
kind: Pod
metadata:
  name: etl-2
  namespace: metrics-b
  labels: {team: analytics, app: etl}
spec:
  nodeSelector: {kubernetes.io/hostname: $worker}
  terminationGracePeriodSeconds: 1
  containers:
  - name: cruncher
    image: busybox:1.36
    command: [sh, -c, 'dd if=/dev/zero of=/cache/blob bs=1M count=180 2>/dev/null && touch /tmp/filled; sleep 86400']
    readinessProbe:
      exec: {command: [test, -f, /tmp/filled]}
      periodSeconds: 2
    resources:
      requests: {cpu: 10m, memory: 200Mi}
      limits: {memory: 300Mi}
    volumeMounts: [{name: cache, mountPath: /cache}]
  - name: uploader
    image: busybox:1.36
    command: [sh, -c, 'sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 8Mi}
  - name: notifier
    image: busybox:1.36
    command: [sh, -c, 'sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 8Mi}
  volumes:
  - name: cache
    emptyDir: {medium: Memory, sizeLimit: 220Mi}
---
apiVersion: v1
kind: Pod
metadata:
  name: cache-warmer
  namespace: metrics-b
  labels: {team: platform, app: cache}
spec:
  nodeSelector: {kubernetes.io/hostname: $worker}
  terminationGracePeriodSeconds: 1
  containers:
  - name: warmer
    image: busybox:1.36
    command: [sh, -c, 'dd if=/dev/zero of=/warm/blob bs=1M count=240 2>/dev/null; sleep 86400']
    resources:
      requests: {cpu: 5m, memory: 260Mi}
      limits: {memory: 360Mi}
    volumeMounts: [{name: warm, mountPath: /warm}]
  volumes:
  - name: warm
    emptyDir: {medium: Memory, sizeLimit: 280Mi}
YAML
kubectl --context "$ctx" -n metrics-a wait --for=condition=Ready pod/report-1 pod/report-2 --timeout=120s >/dev/null 2>&1 || echo "warning: metrics-a pods not Ready" >&2
kubectl --context "$ctx" -n metrics-b wait --for=condition=Ready pod/etl-1 pod/etl-2 pod/cache-warmer --timeout=120s >/dev/null 2>&1 || echo "warning: metrics-b pods not Ready" >&2
# metrics-server needs up to ~60 s for new containers; wait (bounded) until all 10 labelled containers have metrics.
for _ in $(seq 1 18); do
  rows=$(kubectl --context "$ctx" top pod -A -l team=analytics --containers --no-headers 2>/dev/null | wc -l)
  [ "$rows" -ge 10 ] && break
  sleep 5
done
[ "${rows:-0}" -ge 10 ] || echo "warning: container metrics for team=analytics not complete yet" >&2
exit 0
