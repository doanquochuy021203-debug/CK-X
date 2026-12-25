#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
uid=$(k -n ops get cronjob daily-backup -o json | jq -er '
  select(.spec.schedule=="0 2 * * *" and .spec.timeZone=="Etc/UTC" and .spec.suspend==false and .spec.successfulJobsHistoryLimit==3) | .metadata.uid')
audit | jq -se --arg uid "$uid" 'any(.[]; .responseObject.metadata.uid==$uid and .responseObject.spec.suspend==true and
  .responseStatus.code>=200 and .responseStatus.code<300)' >/dev/null
