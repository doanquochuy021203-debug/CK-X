#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 20

k get namespace exercise-20 -o json | jq -e '
  .metadata.labels["pod-security.kubernetes.io/enforce"] == "restricted"' >/dev/null

set +e
out=$(k apply --dry-run=server -f - 2>&1 <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: q20-probe-restricted
  namespace: exercise-20
spec:
  containers:
  - name: probe
    image: busybox:1.36
    command: ["sleep", "10"]
    securityContext:
      privileged: true
YAML
)
rc=$?
set -e

[[ "$rc" -ne 0 ]]
grep -q 'violates PodSecurity "restricted' <<<"$out"
