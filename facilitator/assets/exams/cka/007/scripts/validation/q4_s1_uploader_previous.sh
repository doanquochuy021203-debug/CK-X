#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=ingest-lab
file=/home/candidate/exam/4/uploader-previous.log
[ -s "$file" ] || { echo "$file is missing or empty" >&2; exit 1; }
lines=$(tr -d '\r' <"$file" | sed '/^[[:space:]]*$/d')
[ -n "$lines" ] || exit 1
# Every line is an uploader failure line of ingest-b (the only restarting container) and nothing else.
printf '%s\n' "$lines" | grep -Evq 'ingest-b upload failed: token expired \(attempt [0-9]+\)$' && { echo 'file has lines that are not uploader lines of ingest-b' >&2; exit 1; }
printf '%s\n' "$lines" | grep -Eq 'ingest-a|ingest-c|seq=' && { echo 'file contains lines of other pods/containers' >&2; exit 1; }
# One container instance: a single attempt number.
attempts=$(printf '%s\n' "$lines" | sed -n 's/.*(attempt \([0-9][0-9]*\))$/\1/p' | sort -u)
[ "$(printf '%s\n' "$attempts" | grep -c .)" -eq 1 ] || { echo 'file mixes several container instances' >&2; exit 1; }
n=$attempts
# Instance k prints attempt k; restartCount R means instance R+1 is the newest. While instance R+1 runs, its
# previous instance printed attempt <= R; while it is waiting in CrashLoopBackOff, the newest terminated
# instance (R+1) is the previous one. So attempt N is from a previous instance iff N <= R (running) or N <= R+1.
st=$(kubectl --context "$ctx" -n "$ns" get pod ingest-b -o json 2>/dev/null | jq -r '.status.containerStatuses[] | select(.name == "uploader") | "\(.restartCount) \(if .state.running then "running" else "stopped" end)"' 2>/dev/null)
read -r rc state <<<"$st"
[ -n "${rc:-}" ] || { echo 'cannot read uploader status of ingest-b' >&2; exit 1; }
max=$((rc + 1))
[ "$state" = running ] && max=$rc
if [ "$n" -lt 1 ] || [ "$n" -gt "$max" ]; then
  echo "attempt $n is not from a previous instance (restartCount $rc, $state)" >&2
  exit 1
fi
exit 0
