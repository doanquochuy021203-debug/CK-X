#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=hpa-lab
# Container search of Deployment search: still nginx:1.27, requests cpu 100m and memory 64Mi.
d=$(kubectl --context "$ctx" -n "$ns" get deployment search -o json 2>/dev/null) || { echo 'deployment hpa-lab/search not found' >&2; exit 1; }
printf '%s' "$d" | jq -e '
  [.spec.template.spec.containers[] | select(.name == "search")] | length == 1 and
  (.[0].image == "nginx:1.27") and
  ((.[0].resources.requests.cpu // "") as $c | $c == "100m" or $c == "0.1") and
  ((.[0].resources.requests.memory // "") as $m | $m == "64Mi" or $m == "67108864")' >/dev/null 2>&1 \
  || { echo 'container search must keep nginx:1.27 and request cpu 100m, memory 64Mi' >&2; exit 1; }
exit 0
