#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=ingest-lab
file=/home/candidate/exam/4/parser-errors.txt
[ -s "$file" ] || { echo "$file is missing or empty" >&2; exit 1; }
mtime=$(stat -c %Y "$file") || exit 1
lines=$(tr -d '\r' <"$file" | sed '/^[[:space:]]*$/d')
# Format: "[pod/<pod>/parser] <original line>" and every line is an ERROR line.
printf '%s\n' "$lines" | grep -Evq '^\[pod/ingest-[abc]/parser\] ' && { echo 'a line has no [pod/ingest-x/parser] prefix' >&2; exit 1; }
printf '%s\n' "$lines" | grep -vq 'ERROR' && { echo 'a line does not contain ERROR' >&2; exit 1; }
for p in ingest-a ingest-b ingest-c; do
  mine=$(printf '%s\n' "$lines" | grep -F "[pod/$p/parser] " | sed "s#^\[pod/$p/parser\] ##")
  [ -n "$mine" ] || { echo "no line for $p" >&2; exit 1; }
  log=$(timeout 30 kubectl --context "$ctx" -n "$ns" logs "$p" -c parser 2>/dev/null)
  [ -n "$log" ] || { echo "cannot read parser log of $p" >&2; exit 1; }
  while IFS= read -r line; do
    # Unchanged line of this pod's current parser log ...
    printf '%s\n' "$log" | grep -Fxq -- "$line" || { echo "not a line of $p/parser: $line" >&2; exit 1; }
    # ... and from the 5 minutes before the file was written (30 s tolerance).
    ts=$(date -u -d "${line%% *}" +%s 2>/dev/null) || exit 1
    [ "$ts" -ge $((mtime - 330)) ] || { echo "line older than 5 minutes: $line" >&2; exit 1; }
  done <<<"$mine"
done
exit 0
