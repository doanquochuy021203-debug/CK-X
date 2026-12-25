#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n prod get cm payments-api-config -o json | check '.data["app.env"] | split("\n") | index("DB_HOST=postgres.prod.svc.cluster.local") != null'
