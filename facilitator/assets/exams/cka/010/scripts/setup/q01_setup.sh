#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
rm -f /tmp/exam/dns.txt
namespace frontend
namespace backend
remove -n backend pod network-check --grace-period=0
remove -n frontend service web-ui
k -n frontend apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: web-ui}
spec:
  selector: {matchLabels: {app: web-ui}}
  template:
    metadata: {labels: {app: web-ui}}
    spec:
      containers:
      - name: web
        image: busybox:1.36
        command: [sh, -c, 'echo "web ui online" >/tmp/index.html && exec httpd -f -p 3000 -h /tmp']
        readinessProbe: {httpGet: {path: /, port: 3000}}
---
apiVersion: v1
kind: Service
metadata: {name: web-ui}
spec:
  selector: {app: web-ui-service}
  ports: [{port: 3000, targetPort: 3000}]
YAML
k -n backend run network-check --image=busybox:1.36 --restart=Never --command -- sleep 86400
rollout frontend deployment/web-ui
k -n backend wait --for=condition=Ready pod/network-check --timeout=120s
