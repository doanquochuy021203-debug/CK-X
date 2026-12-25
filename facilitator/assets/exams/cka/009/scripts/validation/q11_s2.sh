#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n restricted get pods -o json | check '.items | length==0'
rejected 'violates PodSecurity "restricted' -n restricted create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: privileged-test}
spec:
  containers:
  - name: test
    image: busybox:1.36
    securityContext: {privileged: true}
YAML
k -n restricted create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: safe-test}
spec:
  securityContext:
    runAsNonRoot: true
    seccompProfile: {type: RuntimeDefault}
  containers:
  - name: test
    image: busybox:1.36
    securityContext:
      allowPrivilegeEscalation: false
      capabilities: {drop: [ALL]}
YAML
