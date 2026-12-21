#!/usr/bin/env bash
set -u
ctx=cka-c2
# A bootstrap token usable for joining (authentication usage) must have been created after setup with a TTL of 2h.
ref=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q6 -o jsonpath='{.metadata.creationTimestamp}' 2>/dev/null)
[ -n "$ref" ] || { echo 'setup record kube-system/ckx-q6 is missing' >&2; exit 1; }
setup=$(date -d "$ref" +%s 2>/dev/null) || exit 1
now=$(date +%s)
rows=$(kubectl --context "$ctx" -n kube-system get secrets --field-selector type=bootstrap.kubernetes.io/token -o json 2>/dev/null \
  | jq -r '.items[] | [.metadata.name, .metadata.creationTimestamp, (.data.expiration // "" | @base64d), (.data["usage-bootstrap-authentication"] // "" | @base64d)] | @tsv' 2>/dev/null)
while IFS=$'\t' read -r name created expires auth; do
  if [ -z "$name" ] || [ -z "$expires" ] || [ "$auth" != true ]; then continue; fi
  c=$(date -d "$created" +%s 2>/dev/null) || continue
  e=$(date -d "$expires" +%s 2>/dev/null) || continue
  ttl=$((e - c))
  if [ "$c" -ge "$setup" ] && [ "$e" -gt "$now" ] && [ "$ttl" -ge 6900 ] && [ "$ttl" -le 7500 ]; then
    exit 0
  fi
done <<<"$rows"
echo 'no bootstrap token with authentication usage and TTL 2h was created after setup' >&2
exit 1
