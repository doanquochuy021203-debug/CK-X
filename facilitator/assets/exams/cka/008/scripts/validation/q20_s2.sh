#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 20

k get namespace exercise-20-baseline -o json | jq -e '
  .metadata.labels["pod-security.kubernetes.io/enforce"] == "baseline"' >/dev/null

k -n exercise-20-baseline get pods -o json | jq -e '
  any(.items[];
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    (((.spec.securityContext.runAsNonRoot // false) == true and
        all(.spec.containers[]; (.securityContext.runAsNonRoot // true) == true)) or
      all(.spec.containers[]; (.securityContext.runAsNonRoot // false) == true)))' >/dev/null

set +e
out=$(k apply --dry-run=server -f - 2>&1 <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: q20-probe-baseline
  namespace: exercise-20-baseline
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
grep -q 'violates PodSecurity "baseline' <<<"$out"
