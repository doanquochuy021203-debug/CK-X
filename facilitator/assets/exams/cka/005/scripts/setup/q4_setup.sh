#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=monitoring-lab
worker=cka-c1-worker
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
kubectl --context "$ctx" -n "$ns" delete deployment cpu-burner backend-idle --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" create deployment cpu-burner --image=busybox:1.36 --replicas=1 -- sh -c 'while true; do :; done' || exit 1
kubectl --context "$ctx" -n "$ns" patch deployment cpu-burner -p '{"spec":{"template":{"metadata":{"labels":{"tier":"backend"}},"spec":{"containers":[{"name":"busybox","resources":{"requests":{"cpu":"10m","memory":"16Mi"}}}]}}}}' || exit 1
kubectl --context "$ctx" -n "$ns" create deployment backend-idle --image=nginx:1.27 --replicas=3 || exit 1
kubectl --context "$ctx" -n "$ns" patch deployment backend-idle -p '{"spec":{"template":{"metadata":{"labels":{"tier":"backend"}},"spec":{"containers":[{"name":"nginx","resources":{"requests":{"cpu":"10m","memory":"16Mi"}}}]}}}}' || exit 1
cat <<YAML | kubectl --context "$ctx" apply -f - || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cache-filler
  namespace: monitoring-lab
spec:
  replicas: 1
  selector:
    matchLabels: {app: cache-filler}
  template:
    metadata:
      labels: {app: cache-filler}
    spec:
      nodeSelector: {kubernetes.io/hostname: $worker}
      containers:
      - name: busybox
        image: busybox:1.36
        command: [sh, -c, 'dd if=/dev/zero of=/fill/blob bs=1M count=512 2>/dev/null; sleep 3600']
        resources:
          requests: {cpu: 10m, memory: 512Mi}
          limits: {memory: 768Mi}
        volumeMounts: [{name: fill, mountPath: /fill}]
      volumes:
      - name: fill
        emptyDir: {medium: Memory, sizeLimit: 600Mi}
YAML
for _ in $(seq 1 24); do
  rows=$(kubectl --context "$ctx" -n "$ns" top pod -l tier=backend --no-headers 2>/dev/null | wc -l)
  [ "$rows" -ge 4 ] && break
  sleep 5
done
top_worker() {
  kubectl --context "$ctx" top node -l '!node-role.kubernetes.io/control-plane' --no-headers 2>/dev/null | awk -v n="$worker" '{v=$5; sub(/%$/, "", v); if ($1 == n) p = v + 0; else if (v + 0 > o) o = v + 0} END {exit !(p > o)}'
}
for _ in $(seq 1 24); do
  top_worker && break
  sleep 5
done
top_worker || echo "warning: $worker is not yet the highest-memory worker node in $ctx" >&2
mkdir -p /home/candidate/exam/4 && rm -f /home/candidate/exam/4/pod.txt /home/candidate/exam/4/node.txt
