#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n team-a get pods -o json | check '.items | length==0'
k -n team-a get limitrange team-a-minimums -o json | check 'any(.spec.limits[]; .type=="Container" and .min.cpu=="100m" and .min.memory=="128Mi")'
rejected 'minimum cpu usage' -n team-a create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: quota-check}
spec:
  containers:
  - name: check
    image: busybox:1.36
    resources: {requests: {cpu: '50m', memory: 128Mi}}
YAML
rejected 'minimum memory usage' -n team-a create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: quota-check}
spec:
  containers:
  - name: check
    image: busybox:1.36
    resources: {requests: {cpu: '100m', memory: 64Mi}}
YAML
k -n team-a create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: quota-check}
spec:
  containers:
  - name: check
    image: busybox:1.36
    resources: {requests: {cpu: '100m', memory: 128Mi}}
YAML
