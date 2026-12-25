#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 11
cp=cka-c5-control-plane
k -n kube-system get deployment coredns -o json | jq -e --arg cp "$cp" '
  (.spec.replicas >= 1) and
  (.status.readyReplicas == .spec.replicas) and
  (.spec.template.spec.nodeSelector["kubernetes.io/hostname"] == $cp)
' >/dev/null || { echo "CoreDNS Deployment is not fully Ready on $cp" >&2; exit 1; }
ready_eps=$(k -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns -o json \
  | jq '[.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]] | length')
[ "${ready_eps:-0}" -ge 1 ] || { echo "kube-dns Service has no ready endpoints" >&2; exit 1; }
pods_bad=$(k -n kube-system get pods -l k8s-app=kube-dns -o json \
  | jq --arg cp "$cp" '[.items[] | select((.metadata.deletionTimestamp // "") == "" and (.spec.nodeName != $cp or (any(.status.conditions[]?; .type=="Ready" and .status=="True") | not)))] | length')
[ "${pods_bad:-1}" -eq 0 ] || { echo "one or more CoreDNS Pods are not Ready on $cp" >&2; exit 1; }
check_dns() {
  local fqdn=$1 ip=$2 out answer
  out=$(k -n exercise-11 exec dns-test -- nslookup "$fqdn" 2>/dev/null | tr -d '\r') || { echo "nslookup failed for $fqdn" >&2; return 1; }
  answer=$(printf '%s\n' "$out" | awk '/^Name:/{f=1} f{print}')
  printf '%s\n' "$answer" | grep -Eq "Address( [0-9]+)?:[[:space:]]+${ip//./\\.}([[:space:]]|$)" || { echo "$fqdn did not resolve to $ip" >&2; return 1; }
}
k8s_ip=$(k -n default get service kubernetes -o jsonpath='{.spec.clusterIP}')
svc_ip=$(k -n exercise-11 get service svc-target -o jsonpath='{.spec.clusterIP}')
[[ -n $k8s_ip && -n $svc_ip ]] || { echo "missing ClusterIP for kubernetes or svc-target" >&2; exit 1; }
check_dns "kubernetes.default.svc.cluster.local" "$k8s_ip"
check_dns "svc-target.exercise-11.svc.cluster.local" "$svc_ip"
