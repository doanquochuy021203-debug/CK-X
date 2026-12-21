#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=logging-lab
file=/home/candidate/exam/4/errors.txt
[ -s "$file" ] || exit 1
lines=$(tr -d '\r' <"$file" | sed '/^[[:space:]]*$/d')
[ "$(printf '%s\n' "$lines" | grep -c .)" -ge 3 ] || exit 1
printf '%s\n' "$lines" | grep -vq 'ERROR' && exit 1
# Every recorded line must be a real line of the current app log file.
log=""
for pod in $(kubectl --context "$ctx" -n "$ns" get pods -l app=ledger-app -o json 2>/dev/null | jq -r '.items[] | select(.metadata.deletionTimestamp == null) | .metadata.name'); do
  log="$log$(timeout 30 kubectl --context "$ctx" -n "$ns" exec "$pod" -c app -- cat /var/log/app/app.log 2>/dev/null)
"
done
[ -n "$log" ] || exit 1
while IFS= read -r line; do
  printf '%s' "$log" | grep -Fxq -- "$line" || exit 1
done <<EOF
$lines
EOF
exit 0
