#!/usr/bin/env bash
set -u
# Q15 s1: CronJob db-migrate has exactly the six required fields.
cj=$(kubectl --context cka-c1 -n batch-lab get cronjob db-migrate -o jsonpath='{.spec.concurrencyPolicy}|{.spec.successfulJobsHistoryLimit}|{.spec.failedJobsHistoryLimit}|{.spec.jobTemplate.spec.backoffLimit}|{.spec.jobTemplate.spec.activeDeadlineSeconds}|{.spec.jobTemplate.spec.template.spec.restartPolicy}' 2>/dev/null) || { echo 'CronJob db-migrate not found' >&2; exit 1; }
want='Forbid|2|1|4|120|OnFailure'
[ "$cj" = "$want" ] || { echo "CronJob spec is '$cj' (expected concurrencyPolicy|successfulJobsHistoryLimit|failedJobsHistoryLimit|backoffLimit|activeDeadlineSeconds|restartPolicy = '$want')" >&2; exit 1; }
exit 0
