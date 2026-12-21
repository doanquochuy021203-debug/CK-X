#!/usr/bin/env bash
set -u
# Q15 s3: resources set; 2 Pods of the newest ReplicaSet Ready and not restarted during 40 s.
k() { kubectl --context cka-c1 -n ha-app "$@"; }
c='.spec.template.spec.containers[?(@.name=="ledger")]'
res=$(k get deployment ledger -o jsonpath="{$c.resources.requests.cpu}|{$c.resources.requests.memory}|{$c.resources.limits.memory}" 2>/dev/null) || exit 1
[ "$res" = '50m|32Mi|64Mi' ] || { echo "resources are '$res'" >&2; exit 1; }
# Fail fast before the long wait if the cheap s1/s2 fixes are missing.
[ -n "$(k get deployment ledger -o jsonpath="{$c.startupProbe.httpGet.path}")" ] || { echo 'no startupProbe' >&2; exit 1; }
[ "$(k get deployment ledger -o jsonpath='{.spec.template.spec.priorityClassName}')" = ledger-critical ] || { echo 'no priorityClassName' >&2; exit 1; }

end=$((SECONDS + 150))
while :; do
  s=$(k get deployment ledger -o jsonpath='{.metadata.generation}|{.status.observedGeneration}|{.status.replicas}|{.status.updatedReplicas}|{.status.readyReplicas}|{.status.availableReplicas}' 2>/dev/null)
  IFS='|' read -r gen obs rep upd rdy avl <<<"$s"
  [ -n "$gen" ] && [ "$gen" = "$obs" ] && [ "$rep" = 2 ] && [ "$upd" = 2 ] && [ "$rdy" = 2 ] && [ "$avl" = 2 ] && break
  [ "$SECONDS" -lt "$end" ] || { echo "rollout not complete: $s" >&2; exit 1; }
  sleep 5
done

snapshot() {
  local rev hash
  rev=$(k get deployment ledger -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')
  hash=$(k get rs -l app=ledger -o jsonpath='{range .items[*]}{.metadata.annotations.deployment\.kubernetes\.io/revision}={.metadata.labels.pod-template-hash}{"\n"}{end}' | awk -F= -v r="$rev" '$1 == r {print $2; exit}')
  [ -n "$hash" ] || return 1
  k get pods -l "app=ledger,pod-template-hash=$hash" -o jsonpath='{range .items[*]}{.metadata.name}|{.metadata.deletionTimestamp}|{.status.conditions[?(@.type=="Ready")].status}|{.status.containerStatuses[0].restartCount}|{.status.containerStatuses[0].containerID}{"\n"}{end}' | awk -F'|' '$2 == ""' | sort
}
check() {
  [ "$(printf '%s\n' "$1" | grep -c '|')" = 2 ] && [ "$(printf '%s\n' "$1" | awk -F'|' '$3 == "True"' | grep -c '|')" = 2 ]
}
before=$(snapshot) || { echo 'newest ReplicaSet not found' >&2; exit 1; }
check "$before" || { echo "expected 2 Ready Pods: $before" >&2; exit 1; }
sleep 40
after=$(snapshot) || exit 1
check "$after" || { echo "Pods not Ready after 40 s: $after" >&2; exit 1; }
[ "$before" = "$after" ] || { printf 'Pods restarted or changed during 40 s:\n%s\n---\n%s\n' "$before" "$after" >&2; exit 1; }
exit 0
