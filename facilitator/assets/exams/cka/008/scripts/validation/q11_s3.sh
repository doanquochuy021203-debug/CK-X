#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 11
worker=cka-c5-worker
[[ -s $work/kube-proxy-pod.json ]] || { echo "missing $work/kube-proxy-pod.json" >&2; exit 1; }
[[ -s $work/kube-proxy-mode ]] || { echo "missing $work/kube-proxy-mode" >&2; exit 1; }
[[ -s $work/svc-target-rules.txt ]] || { echo "missing $work/svc-target-rules.txt" >&2; exit 1; }
nready=$(k get node "$worker" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
[ "$nready" = "True" ] || { echo "node $worker is not Ready" >&2; exit 1; }
live_kp=$(k -n kube-system get pods -l k8s-app=kube-proxy --field-selector "spec.nodeName=$worker" -o json \
  | jq -c '[.items[] | select((.metadata.deletionTimestamp // "") == "")][0] // empty')
[[ -n $live_kp ]] || { echo "no live kube-proxy Pod found on $worker" >&2; exit 1; }
printf '%s' "$live_kp" | jq -e 'any(.status.conditions[]?; .type=="Ready" and .status=="True")' >/dev/null || { echo "live kube-proxy Pod on $worker is not Ready" >&2; exit 1; }
live_uid=$(printf '%s' "$live_kp" | jq -r '.metadata.uid')
live_name=$(printf '%s' "$live_kp" | jq -r '.metadata.name')
jq -e --arg uid "$live_uid" --arg name "$live_name" --arg node "$worker" '
  .kind == "Pod" and
  .metadata.namespace == "kube-system" and
  .metadata.labels["k8s-app"] == "kube-proxy" and
  .metadata.name == $name and
  .metadata.uid == $uid and
  .spec.nodeName == $node and
  any(.status.conditions[]?; .type=="Ready" and .status=="True")
' "$work/kube-proxy-pod.json" >/dev/null || { echo "kube-proxy-pod.json does not match live Ready kube-proxy Pod on $worker" >&2; exit 1; }
real_mode=$(k -n kube-system get configmap kube-proxy -o jsonpath='{.data.config\.conf}' \
  | grep -v '^[[:space:]]*#' \
  | sed -n 's/^[[:space:]]*mode:[[:space:]]*//p' | head -n 1 | tr -d '"'\'' \r' || true)
[ -n "$real_mode" ] || real_mode=iptables
got_mode=$(tr -d '\r' < "$work/kube-proxy-mode" | xargs)
[ "$got_mode" = "$real_mode" ] || { echo "kube-proxy-mode '$got_mode' does not match live mode '$real_mode'" >&2; exit 1; }
svc_ip=$(k -n exercise-11 get service svc-target -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
[[ -n $svc_ip ]] || { echo "missing live Service exercise-11/svc-target ClusterIP" >&2; exit 1; }
ip_re=${svc_ip//./\\.}
grep -Eq "(^|[^0-9.])${ip_re}([^0-9.]|$)" "$work/svc-target-rules.txt" || { echo "svc-target-rules.txt does not contain exact live ClusterIP $svc_ip" >&2; exit 1; }
grep -Eq '(-A |dnat|ct |meta |comment|KUBE-)' "$work/svc-target-rules.txt" || { echo "svc-target-rules.txt does not contain iptables/nftables rule lines" >&2; exit 1; }
# Read all of the rules. Early termination of grep -q can send SIGPIPE
# upstream and make pipefail reject a match in a large ruleset.
if [ "$real_mode" = "nftables" ]; then
  rules=(nft list ruleset)
else
  rules=(iptables-save)
fi
ckx-node "$worker" "${rules[@]}" 2>/dev/null | grep -E "(^|[^0-9.])${ip_re}([^0-9.]|$)" >/dev/null || {
  echo "live $real_mode rules on $worker do not contain $svc_ip" >&2
  exit 1
}
