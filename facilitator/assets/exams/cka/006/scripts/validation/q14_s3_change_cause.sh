#!/usr/bin/env bash
set -u
# Q14 s3: change-cause "v5 config" on the Deployment and on the newest revision in rollout history,
# and that newest revision is the one carrying the ConfigMap volume.
k() { kubectl --context cka-c1 -n config-lab "$@"; }
cause=$(k get deployment profile -o jsonpath='{.metadata.annotations.kubernetes\.io/change-cause}' 2>/dev/null) || exit 1
[ "$cause" = 'v5 config' ] || { echo "Deployment change-cause is '$cause'" >&2; exit 1; }
hist=$(k rollout history deployment/profile 2>/dev/null) || exit 1
last=$(printf '%s\n' "$hist" | awk '$1 ~ /^[0-9]+$/' | sort -n -k1,1 | tail -n 1)
lastrev=$(printf '%s\n' "$last" | awk '{print $1}')
lastcause=$(printf '%s\n' "$last" | sed -E 's/^[0-9]+[[:space:]]+//; s/[[:space:]]+$//')
[ "$lastcause" = 'v5 config' ] || { echo "newest revision $lastrev has change-cause '$lastcause'" >&2; exit 1; }
vols=$(k get rs -l app=profile -o jsonpath='{range .items[*]}{.metadata.annotations.deployment\.kubernetes\.io/revision}={.spec.template.spec.volumes[*].configMap.name}{"\n"}{end}' | awk -F= -v r="$lastrev" '$1 == r {print $2}')
printf '%s\n' "$vols" | tr ' ' '\n' | grep -qx profile-config || { echo "revision $lastrev does not mount ConfigMap profile-config" >&2; exit 1; }
exit 0
