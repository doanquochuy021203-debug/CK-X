#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c3 27

# Fail fast if nodes or calico-node are not Ready.
k get nodes -o json | jq -e '
  (.items | length) >= 2 and
  all(.items[]; any(.status.conditions[]?; .type == "Ready" and .status == "True"))' >/dev/null
k -n calico-system get daemonset calico-node -o json | jq -e '
  (.status.desiredNumberScheduled // 0) >= 2 and
  .status.numberReady == .status.desiredNumberScheduled' >/dev/null

expected=$(k -n kube-system get cm kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' \
  | awk '/podSubnet:/ {print $2; exit}')
[[ -n "$expected" ]]

test_ns="q27-nettest-$$"
cleanup() {
  k delete namespace "$test_ns" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
}
trap cleanup EXIT

k create namespace "$test_ns" >/dev/null
k -n "$test_ns" run srv --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"spec":{"nodeName":"cka-c3-worker"}}' \
  -- sh -c 'mkdir -p /www && echo q27-ok > /www/index.html && exec httpd -f -p 8080 -h /www' >/dev/null
k -n "$test_ns" run cli --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"spec":{"nodeName":"cka-c3-control-plane"}}' \
  -- sleep 180 >/dev/null

ready "$test_ns" srv 90s >/dev/null
ready "$test_ns" cli 90s >/dev/null

srv_info=$(k -n "$test_ns" get pod srv -o jsonpath='{.status.podIP}{"\t"}{.status.hostIP}')
cli_info=$(k -n "$test_ns" get pod cli -o jsonpath='{.status.podIP}{"\t"}{.status.hostIP}')
IFS=$'\t' read -r srv_ip srv_host <<<"$srv_info"
IFS=$'\t' read -r cli_ip cli_host <<<"$cli_info"

[[ -n "$srv_ip" && -n "$cli_ip" && "$srv_host" != "$cli_host" ]]
jq -en --arg sip "$srv_ip" --arg cip "$cli_ip" --arg cidr "$expected" '
  def ip_num: split(".") | map(tonumber) | (((.[0]*256 + .[1])*256 + .[2])*256 + .[3]);
  def in_cidr($c):
    ($c | split("/")) as $p |
    ($p[0] | ip_num) as $net |
    ($p[1] | tonumber) as $bits |
    if $bits == 0 then true
    else
      (reduce range(0; 32 - $bits) as $_ (1; . * 2)) as $block |
      ((ip_num / $block) | floor) == (($net / $block) | floor)
    end;
  ($sip | in_cidr($cidr)) and ($cip | in_cidr($cidr))' >/dev/null

# Positive check: cross-node HTTP succeeds before NetworkPolicy.
ok=0
for _ in $(seq 1 10); do
  if k -n "$test_ns" exec cli -- wget -qO- -T 5 "http://${srv_ip}:8080/" 2>/dev/null | grep -qx "q27-ok"; then
    ok=1
    break
  fi
  sleep 2
done
[[ "$ok" -eq 1 ]]

# Negative check: default-deny Ingress NetworkPolicy blocks cross-node HTTP with a timeout.
k -n "$test_ns" apply -f - >/dev/null <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-srv
spec:
  podSelector:
    matchLabels:
      run: srv
  policyTypes:
  - Ingress
  ingress: []
YAML

denied=0
for _ in $(seq 1 10); do
  set +e
  out=$(k -n "$test_ns" exec cli -- wget -qO- -T 3 "http://${srv_ip}:8080/" 2>&1)
  rc=$?
  set -e
  if [[ "$rc" -ne 0 ]] && grep -Eqi 'timed out|timeout' <<<"$out"; then
    denied=1
    break
  fi
  sleep 2
done
[[ "$denied" -eq 1 ]]
