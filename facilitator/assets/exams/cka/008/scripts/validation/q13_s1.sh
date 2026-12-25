#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 13
h() { helm --kube-context "$context" -n exercise-13 "$@"; }
k get namespace exercise-13 >/dev/null
helm repo list -o json | jq -e 'any(.[]; (.url | rtrimstr("/"))=="https://charts.bitnami.com/bitnami")'
h history web -o json | jq -e 'any(.[]; .revision==1 and .chart=="nginx-18.3.5")'
h get values web --revision 1 --all -o json | jq -e '(.replicaCount | tonumber)==2'
