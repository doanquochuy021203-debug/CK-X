#!/usr/bin/env bash
set -u
# Q14 s3: projected volume edge-conf (sources ConfigMap edge-config and Secret edge-tls) mounted read-only at /etc/edge;
# inside a Ready Pod of the newest ReplicaSet /etc/edge contains edge.conf and tls.crt.
k() { kubectl --context cka-c1 -n edge-lab "$@"; }
d=$(k get deployment edge -o json 2>/dev/null) || { echo 'Deployment edge not found' >&2; exit 1; }
printf '%s' "$d" | jq -e '
  any((.spec.template.spec.volumes // [])[]; .name == "edge-conf"
      and any((.projected.sources // [])[]; .configMap.name == "edge-config")
      and any((.projected.sources // [])[]; .secret.name == "edge-tls"))' >/dev/null 2>&1 \
  || { echo 'no projected volume edge-conf with sources configMap edge-config and secret edge-tls' >&2; exit 1; }
printf '%s' "$d" | jq -e '
  any((.spec.template.spec.containers[0].volumeMounts // [])[]; .name == "edge-conf" and .mountPath == "/etc/edge" and .readOnly == true)' >/dev/null 2>&1 \
  || { echo 'edge-conf is not mounted read-only at /etc/edge in the container' >&2; exit 1; }

# Wait (bounded) for the rollout, then check inside a Ready Pod of the newest ReplicaSet.
end=$((SECONDS + 90))
while :; do
  s=$(k get deployment edge -o jsonpath='{.metadata.generation}|{.status.observedGeneration}|{.status.replicas}|{.status.updatedReplicas}|{.status.readyReplicas}' 2>/dev/null)
  IFS='|' read -r gen obs rep upd rdy <<<"$s"
  [ -n "$gen" ] && [ "$gen" = "$obs" ] && [ -n "$rep" ] && [ "$rep" = "$upd" ] && [ "$rdy" = "$upd" ] && [ "$rdy" != 0 ] && break
  [ "$SECONDS" -lt "$end" ] || { echo "rollout not complete: $s" >&2; exit 1; }
  sleep 3
done
rev=$(k get deployment edge -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')
hash=$(k get rs -l app=edge -o jsonpath='{range .items[*]}{.metadata.annotations.deployment\.kubernetes\.io/revision}={.metadata.labels.pod-template-hash}{"\n"}{end}' | awk -F= -v r="$rev" '$1 == r {print $2; exit}')
[ -n "$hash" ] || { echo 'newest ReplicaSet not found' >&2; exit 1; }
pod=$(k get pods -l "app=edge,pod-template-hash=$hash" -o jsonpath='{range .items[*]}{.metadata.name}|{.metadata.deletionTimestamp}|{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' | awk -F'|' '$2 == "" && $3 == "True" {print $1; exit}')
[ -n "$pod" ] || { echo 'no Ready Pod in the newest ReplicaSet' >&2; exit 1; }
files=$(timeout 20 kubectl --context cka-c1 -n edge-lab exec "$pod" -- ls /etc/edge 2>/dev/null) || { echo "cannot list /etc/edge in $pod" >&2; exit 1; }
printf '%s\n' "$files" | grep -qx 'edge.conf' || { echo '/etc/edge/edge.conf missing' >&2; exit 1; }
printf '%s\n' "$files" | grep -qx 'tls.crt' || { echo '/etc/edge/tls.crt missing' >&2; exit 1; }
timeout 20 kubectl --context cka-c1 -n edge-lab exec "$pod" -- cat /etc/edge/edge.conf 2>/dev/null | grep -q 'server_name edge.ckx.local' || { echo '/etc/edge/edge.conf content does not come from ConfigMap edge-config' >&2; exit 1; }
timeout 20 kubectl --context cka-c1 -n edge-lab exec "$pod" -- cat /etc/edge/tls.crt 2>/dev/null | grep -q 'BEGIN CERTIFICATE' || { echo '/etc/edge/tls.crt content does not come from Secret edge-tls' >&2; exit 1; }
exit 0
