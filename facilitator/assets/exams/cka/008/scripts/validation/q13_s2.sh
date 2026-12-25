#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 13
h() { helm --kube-context "$context" -n exercise-13 "$@"; }
revisions=$(h history web -o json | jq -r '.[] | select(.revision>1 and .status!="failed" and (.chart|startswith("nginx-"))) | .revision')
for revision in $revisions; do
  if h get values web --revision "$revision" --all -o json | jq -e '(.replicaCount | tonumber)==3'; then exit 0; fi
done
exit 1
