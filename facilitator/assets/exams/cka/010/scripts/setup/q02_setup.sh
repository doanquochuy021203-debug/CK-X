#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace prod
remove -n prod deployment payment-service --cascade=foreground
k -n prod apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: payment-service}
spec:
  replicas: 1
  selector: {matchLabels: {app: payment-service}}
  template:
    metadata: {labels: {app: payment-service}}
    spec:
      containers:
      - name: app
        image: nginx:1.28
        command: [sh, -c, 'exec nginx -g "daemon off;"']
        readinessProbe: {httpGet: {path: /, port: 80}}
YAML
rollout prod deployment/payment-service
# This image has a shell but no nginx binary, giving a real failure in logs.
k -n prod set image deployment/payment-service app=busybox:1.36
for attempt in {1..45}; do
  if k -n prod get pods -l app=payment-service -o json | jq -e '
    any(.items[]; .spec.containers[0].image=="busybox:1.36" and .status.containerStatuses[0].restartCount>0)' >/dev/null; then
    exit 0
  fi
  sleep 2
done
exit 1
