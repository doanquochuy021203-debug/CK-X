#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n apps get deploy app-deploy -o json | jq -e '
  .spec.template.spec.containers[] | select(.name=="app") | .env as $env |
  all("username","password","database"; . as $key | any($env[]?;
    .name==("DB_"+($key|ascii_upcase)) and .valueFrom.secretKeyRef.name=="db-creds" and .valueFrom.secretKeyRef.key==$key))' >/dev/null
k -n apps rollout status deployment/app-deploy --timeout=15s
k -n apps exec deployment/app-deploy -c app -- sh -c 'test "$DB_USERNAME" = dbuser && test "$DB_PASSWORD" = secret123 && test "$DB_DATABASE" = appdb'
