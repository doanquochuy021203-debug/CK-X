#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n ops get cronjob daily-backup -o json | jq -e '.spec.jobTemplate.spec.template.spec.containers[0].image=="busybox:1.36"' >/dev/null
job=ckx-backup-$RANDOM
k -n ops create job "$job" --from=cronjob/daily-backup
trap 'k -n ops delete job "$job" --wait=false --ignore-not-found >/dev/null' EXIT
k -n ops wait --for=condition=Complete "job/$job" --timeout=45s
[[ $(k -n ops logs "job/$job") == 'backup started' ]]
