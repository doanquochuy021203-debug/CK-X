#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
dep=$(k -n prod get deploy payment-service -o json)
jq -e '.spec.replicas==1 and (.metadata.annotations["deployment.kubernetes.io/revision"]|tonumber)>=3 and
  any(.spec.template.spec.containers[]; .name=="app" and .image=="nginx:1.28")' <<<"$dep" >/dev/null
k -n prod get rs -o json | jq -e --arg uid "$(jq -r .metadata.uid <<<"$dep")" '
  any(.items[]; .metadata.ownerReferences[0].uid==$uid and .spec.template.spec.containers[0].image=="busybox:1.36" and .spec.replicas==0)' >/dev/null
k -n prod rollout status deployment/payment-service --timeout=20s
k -n prod exec deployment/payment-service -- curl -fsS --max-time 5 http://localhost/ | grep -F 'Welcome to nginx' >/dev/null
