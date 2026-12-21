#!/usr/bin/env bash
set -u
# Q15: Deployment ledger starts serving only after 30 s; the livenessProbe kills it first (CrashLoopBackOff).
ctx=cka-c1
ns=ha-app
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
k delete deployment ledger --ignore-not-found=true --cascade=foreground --timeout=120s || exit 1
kubectl --context "$ctx" delete priorityclass ledger-critical --ignore-not-found=true || exit 1
end=$((SECONDS + 120))
while [ -n "$(k get rs,pods -l app=ledger -o name 2>/dev/null)" ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'old ledger ReplicaSets/Pods still present' >&2; exit 1; }
  sleep 3
done

k apply -f - <<'EOF' || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ledger
  namespace: ha-app
  labels:
    app: ledger
spec:
  replicas: 2
  selector:
    matchLabels:
      app: ledger
  template:
    metadata:
      labels:
        app: ledger
    spec:
      containers:
        - name: ledger
          image: busybox:1.36
          command:
            - sh
            - -c
            - sleep 30; mkdir -p /w; echo ok > /w/healthz; exec httpd -f -p 8080 -h /w
          ports:
            - containerPort: 8080
          livenessProbe:
            httpGet:
              path: /healthz
              port: 8080
            initialDelaySeconds: 5
            failureThreshold: 2
EOF

# Bounded, non-fatal: wait until a ledger container has been restarted by the livenessProbe.
end=$((SECONDS + 90))
until k get pods -l app=ledger -o jsonpath='{range .items[*]}{.status.containerStatuses[0].restartCount}{"\n"}{end}' 2>/dev/null | grep -Eq '^[1-9]'; do
  [ "$SECONDS" -lt "$end" ] || { echo 'warning: no ledger restart observed yet' >&2; break; }
  sleep 5
done
exit 0
