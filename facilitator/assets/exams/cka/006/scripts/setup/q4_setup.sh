#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=logging-lab
dir=/home/candidate/exam/4
mkdir -p "$dir" && rm -f "$dir/errors.txt"
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
kubectl --context "$ctx" -n "$ns" delete deployment ledger-app --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
# The app writes numbered INFO/ERROR lines (one per second, ERROR every 5th) only to a file on the emptyDir "logs".
# Pinned to cka-c1-worker (cka-c1-worker2 is reserved by Q9).
cat <<'YAML' | kubectl --context "$ctx" apply -f - || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ledger-app
  namespace: logging-lab
  labels: {app: ledger-app}
spec:
  replicas: 1
  selector:
    matchLabels: {app: ledger-app}
  template:
    metadata:
      labels: {app: ledger-app}
    spec:
      nodeSelector: {kubernetes.io/hostname: cka-c1-worker}
      terminationGracePeriodSeconds: 5
      containers:
      - name: app
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command:
        - sh
        - -c
        - |
          mkdir -p /var/log/app
          i=0
          while true; do
            i=$((i+1))
            ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
            if [ $((i % 5)) -eq 0 ]; then
              echo "$ts seq=$i level=ERROR msg=ledger entry $i rejected: checksum mismatch"
            else
              echo "$ts seq=$i level=INFO msg=ledger entry $i committed"
            fi >> /var/log/app/app.log
            sleep 1
          done
        resources:
          requests: {cpu: 10m, memory: 16Mi}
        volumeMounts:
        - name: logs
          mountPath: /var/log/app
      volumes:
      - name: logs
        emptyDir: {}
YAML
# Store the server-side app container spec so the grader can prove the candidate did not change it.
containers=$(kubectl --context "$ctx" -n "$ns" get deployment ledger-app -o json | jq -S -c '.spec.template.spec.containers') || exit 1
[ -n "$containers" ] || exit 1
kubectl --context "$ctx" -n kube-system create configmap ckx-q4 --from-literal=containers="$containers" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - >/dev/null || exit 1
kubectl --context "$ctx" -n "$ns" rollout status deployment/ledger-app --timeout=120s >/dev/null 2>&1 || echo "warning: ledger-app not rolled out" >&2
exit 0
