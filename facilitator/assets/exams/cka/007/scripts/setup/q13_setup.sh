#!/usr/bin/env bash
set -u
# Q13: StatefulSet kv (4 replicas, nginx:1.25, RollingUpdate partition 0) behind headless Service kv.
# Every run deletes and recreates the StatefulSet (unsolved again) and stores its new uid in sts-lab/ckx-q13.
ctx=cka-c1
ns=sts-lab
k() { kubectl --context "$ctx" -n "$ns" "$@"; }
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - >/dev/null || exit 1
k delete configmap ckx-q13 --ignore-not-found=true >/dev/null || exit 1
k delete statefulset kv --ignore-not-found=true --cascade=foreground --timeout=120s >/dev/null || exit 1
end=$((SECONDS + 120))
while [ -n "$(k get pods -l app=kv -o name 2>/dev/null)" ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'old kv pods still present' >&2; exit 1; }
  sleep 3
done
k apply -f - >/dev/null <<'YAML' || exit 1
apiVersion: v1
kind: Service
metadata:
  name: kv
  namespace: sts-lab
  labels: {app: kv}
spec:
  clusterIP: None
  selector: {app: kv}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: kv
  namespace: sts-lab
  labels: {app: kv}
spec:
  serviceName: kv
  replicas: 4
  podManagementPolicy: Parallel
  revisionHistoryLimit: 10
  updateStrategy:
    type: RollingUpdate
    rollingUpdate:
      partition: 0
  selector:
    matchLabels: {app: kv}
  template:
    metadata:
      labels: {app: kv}
    spec:
      terminationGracePeriodSeconds: 5
      containers:
      - name: nginx
        image: nginx:1.25
        imagePullPolicy: IfNotPresent
        ports: [{containerPort: 80, name: http}]
        readinessProbe:
          httpGet: {path: /, port: 80}
          periodSeconds: 3
YAML
uid=$(k get statefulset kv -o jsonpath='{.metadata.uid}') || exit 1
[ -n "$uid" ] || exit 1
k create configmap ckx-q13 --from-literal=uid="$uid" >/dev/null || exit 1
end=$((SECONDS + 180))
until [ "$(k get statefulset kv -o jsonpath='{.status.readyReplicas}' 2>/dev/null)" = 4 ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'warning: StatefulSet kv does not have 4 Ready replicas yet' >&2; break; }
  sleep 3
done
exit 0
