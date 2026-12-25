#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n apps get secret db-creds -o json | jq -e '
  (.data.username|@base64d)=="dbuser" and (.data.password|@base64d)=="secret123" and (.data.database|@base64d)=="appdb"' >/dev/null
