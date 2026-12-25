#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 32

pod_ips=$(k -n exercise-32 get pods -l app=payments -o json | jq -c '
  [.items[] | select(any(.status.conditions[]?; .type == "Ready" and .status == "True")) | .status.podIP] | unique | sort')
[[ $(jq 'length' <<<"$pod_ips") -eq 2 ]]

k -n exercise-32 get endpointslices -l kubernetes.io/service-name=payments -o json | jq -e --argjson want "$pod_ips" '
  any(.items[].ports[]?; .port == 80 and (.protocol // "TCP") == "TCP") and
  (([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | unique | sort) == $want)' >/dev/null

cluster_ip=$(k -n exercise-32 get service payments -o jsonpath='{.spec.clusterIP}')
[[ -n "$cluster_ip" && "$cluster_ip" != "None" ]]

dns_out=$(k -n exercise-32 exec netcheck -- nslookup payments.exercise-32.svc.cluster.local 2>&1)
grep -Fq "$cluster_ip" <<<"$dns_out"

body=$(k -n exercise-32 exec netcheck -- wget -qO- -T 3 http://payments.exercise-32.svc.cluster.local)
grep -q "Welcome to nginx!" <<<"$body"
