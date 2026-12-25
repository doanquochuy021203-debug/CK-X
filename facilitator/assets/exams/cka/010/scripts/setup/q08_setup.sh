#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace legacy
remove -n legacy service legacy-app
k -n legacy apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: legacy-app}
spec:
  replicas: 2
  selector: {matchLabels: {app: legacy}}
  template:
    metadata: {labels: {app: legacy}}
    spec:
      containers:
      - name: web
        image: busybox:1.36
        command: [sh, -c, 'echo "legacy service ok" >/tmp/index.html && exec httpd -f -p 3000 -h /tmp']
        readinessProbe: {httpGet: {path: /, port: 3000}}
---
apiVersion: v1
kind: Pod
metadata: {name: nodeport-check}
spec:
  containers:
  - {name: check, image: 'busybox:1.36', command: [sleep, '86400']}
YAML
rollout legacy deployment/legacy-app
k -n legacy wait --for=condition=Ready pod/nodeport-check --timeout=120s
