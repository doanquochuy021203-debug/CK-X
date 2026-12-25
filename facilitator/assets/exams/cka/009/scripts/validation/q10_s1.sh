#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n team-a get quota team-a-quota -o json | check '.spec.hard["requests.cpu"]=="4" and .spec.hard["requests.memory"]=="8Gi"'
rejected 'exceeded quota: team-a-quota' -n team-a create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: quota-check}
spec:
  containers:
  - name: check
    image: busybox:1.36
    resources: {requests: {cpu: '5', memory: 9Gi}}
YAML
