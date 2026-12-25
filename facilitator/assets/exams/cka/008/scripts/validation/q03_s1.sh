#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 03
k -n exercise-03 get configmap app-config -o json | jq -e '
  .data.APP_MODE == "production" and .data.LOG_LEVEL == "debug"'
k -n exercise-03 get secret db-creds -o json | jq -e '
  .type == "Opaque" and
  (.data.DB_USER | @base64d) == "admin" and
  (.data.DB_PASS | @base64d) == "s3cretP@ss"'
