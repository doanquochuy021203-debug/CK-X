#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=orders-lab
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
kubectl --context "$ctx" -n "$ns" delete deployment orders --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" delete configmap orders-config --ignore-not-found=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" create configmap orders-config --from-literal=application.conf='mode=serve' || exit 1
cat <<'YAML' | kubectl --context "$ctx" apply -f - || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders
  namespace: orders-lab
spec:
  replicas: 2
  selector:
    matchLabels: {app: orders}
  template:
    metadata:
      labels: {app: orders}
    spec:
      containers:
      - name: app
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command: [sh, -c, "test -s /etc/orders/app.conf || { echo 'ERROR: required /etc/orders/app.conf is missing or empty'; exit 1; }; echo 'orders app started'; while true; do sleep 3600; done"]
        volumeMounts: [{name: config, mountPath: /etc/orders, readOnly: true}]
      - name: sidecar
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command: [sh, -c, 'while true; do sleep 3600; done']
      volumes:
      - name: config
        configMap:
          name: orders-config
          items: [{key: application.conf, path: settings.conf}]
YAML
mkdir -p /home/candidate/exam/5
