#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 33

k -n exercise-33 get service catalog-svc -o json | jq -e '
  .spec.type == "NodePort" and
  any(.spec.ports[];
    .port == 80 and
    .targetPort == "web" and
    .nodePort == 30080 and
    (.protocol // "TCP") == "TCP")' >/dev/null

pod_ips=$(k -n exercise-33 get pods -l app=catalog -o json | jq -c '
  [.items[] | select(any(.status.conditions[]?; .type == "Ready" and .status == "True")) | .status.podIP] | unique | sort')
[[ $(jq 'length' <<<"$pod_ips") -eq 2 ]]

k -n exercise-33 get endpointslices -l kubernetes.io/service-name=catalog-svc -o json | jq -e --argjson want "$pod_ips" '
  any(.items[].ports[]?; .port == 80 and (.protocol // "TCP") == "TCP") and
  (([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | unique | sort) == $want)' >/dev/null

node_ip=$(k get nodes -o json | jq -er '
  [.items[] | select((.metadata.labels | has("node-role.kubernetes.io/control-plane")) | not) |
    .status.addresses[] | select(.type == "InternalIP") | .address] | .[0] //
  empty')
if [[ -z "$node_ip" ]]; then
  node_ip=$(k get nodes -o json | jq -er '.items[0].status.addresses[] | select(.type == "InternalIP") | .address')
fi

probe="q33-probe-$$"
cleanup() {
  k -n exercise-33 delete pod "$probe" --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

k -n exercise-33 run "$probe" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sleep 60 >/dev/null
ready exercise-33 "$probe" 60s >/dev/null

body_svc=$(k -n exercise-33 exec "$probe" -- wget -qO- -T 5 http://catalog-svc.exercise-33.svc.cluster.local:80)
grep -q "Welcome to nginx!" <<<"$body_svc"
body_node=$(k -n exercise-33 exec "$probe" -- wget -qO- -T 5 "http://${node_ip}:30080")
grep -q "Welcome to nginx!" <<<"$body_node"
