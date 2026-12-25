#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace prod
k -n prod delete deployment/payments-api configmap/payments-api-config --ignore-not-found --timeout=90s
k apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: payments-api, namespace: prod}
spec:
  replicas: 1
  selector: {matchLabels: {app: payments-api}}
  template:
    metadata: {labels: {app: payments-api}}
    spec:
      terminationGracePeriodSeconds: 1
      containers:
      - name: app
        image: busybox:1.36
        command:
        - sh
        - -c
        - |
          grep -Fxq 'DB_HOST=postgres.prod.svc.cluster.local' /etc/app/app.env || {
            echo 'Missing or invalid DB_HOST in /etc/app/app.env' >&2
            exit 1
          }
          exec httpd -f -p 8080 -h /tmp
        readinessProbe:
          tcpSocket: {port: 8080}
          periodSeconds: 2
YAML
broken() {
  k -n prod get pod -l app=payments-api -o json | check 'any(.items[].status.containerStatuses[]?; .state.waiting.reason=="CrashLoopBackOff")'
}
retry 75 broken
