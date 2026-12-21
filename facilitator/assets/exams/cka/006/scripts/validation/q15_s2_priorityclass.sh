#!/usr/bin/env bash
set -u
# Q15 s2: PriorityClass ledger-critical (100000, PreemptLowerPriority, not global default) used by the ledger Pods.
ctx=cka-c1
k() { kubectl --context "$ctx" -n ha-app "$@"; }
pc=$(kubectl --context "$ctx" get priorityclass ledger-critical -o jsonpath='{.value}|{.preemptionPolicy}|{.globalDefault}' 2>/dev/null) || exit 1
case "$pc" in
  '100000|PreemptLowerPriority|' | '100000|PreemptLowerPriority|false') ;;
  *) echo "PriorityClass is '$pc'" >&2; exit 1 ;;
esac
[ "$(k get deployment ledger -o jsonpath='{.spec.template.spec.priorityClassName}' 2>/dev/null)" = ledger-critical ] || { echo 'Deployment does not use ledger-critical' >&2; exit 1; }
# Pods of the newest ReplicaSet must have the resolved priority (bounded wait for them to be created).
end=$((SECONDS + 60))
while :; do
  rev=$(k get deployment ledger -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')
  hash=$(k get rs -l app=ledger -o jsonpath='{range .items[*]}{.metadata.annotations.deployment\.kubernetes\.io/revision}={.metadata.labels.pod-template-hash}{"\n"}{end}' | awk -F= -v r="$rev" '$1 == r {print $2; exit}')
  if [ -n "$hash" ]; then
    pods=$(k get pods -l "app=ledger,pod-template-hash=$hash" -o jsonpath='{range .items[*]}{.metadata.deletionTimestamp}|{.spec.priority}|{.spec.priorityClassName}{"\n"}{end}' | awk -F'|' '$1 == ""')
    total=$(printf '%s\n' "$pods" | grep -c '|')
    good=$(printf '%s\n' "$pods" | grep -c '^|100000|ledger-critical$')
    [ "$total" -ge 1 ] && [ "$total" = "$good" ] && exit 0
  fi
  [ "$SECONDS" -lt "$end" ] || { echo 'ledger Pods do not have priority 100000' >&2; exit 1; }
  sleep 3
done
