#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
rm -f /tmp/exam/pdb.txt
namespace apps
k uncordon cka-c1-worker2
remove -n apps pdb web-pdb
remove -n apps deployment web --cascade=foreground
k -n apps apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: web}
spec:
  replicas: 10
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      terminationGracePeriodSeconds: 2
      nodeSelector: {kubernetes.io/hostname: cka-c1-worker2}
      containers:
      - {name: web, image: 'nginx:1.28'}
YAML
rollout apps deployment/web
k -n apps get pods -l app=web -o json | jq -e '[.items[].metadata.name] | select(length==10)' > /tmp/exam/.web-pods
