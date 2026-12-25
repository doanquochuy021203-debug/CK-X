#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k get ns restricted -o json | jq -e '.metadata.labels | .["pod-security.kubernetes.io/enforce"]=="restricted" and .["pod-security.kubernetes.io/warn"]=="restricted"' >/dev/null
ready restricted restricted-pod
k -n restricted get pod restricted-pod -o json | jq -e '.spec as $s | any($s.containers[]; .image=="registry.k8s.io/pause:3.10") and
  all($s.containers[]; (.securityContext.runAsNonRoot // $s.securityContext.runAsNonRoot)==true and
     .securityContext.allowPrivilegeEscalation==false and (.securityContext.capabilities.drop|index("ALL"))!=null and
     (.securityContext.seccompProfile.type // $s.securityContext.seccompProfile.type | IN("RuntimeDefault","Localhost")))' >/dev/null
left=$(k -n restricted get pod blocked-pod --ignore-not-found -o name)
[[ -z $left ]]
if error=$(k -n restricted run blocked-pod --dry-run=server --image=busybox:1.36 --restart=Never --privileged 2>&1); then exit 1; fi
grep -F 'violates PodSecurity "restricted' <<<"$error" >/dev/null
