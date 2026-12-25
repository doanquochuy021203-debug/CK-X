#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 03
ready exercise-03 app
k -n exercise-03 get pod app -o json | jq -e '
  ([.spec.volumes[]? | select(.configMap.name == "app-config") | .name]) as $vols |
  any(.spec.containers[];
    any(.volumeMounts[]?; (.name as $n | $vols | index($n) != null) and (.mountPath | rtrimstr("/")) == "/etc/config"))'
k -n exercise-03 exec app -- sh -c '
  [ -f /etc/config/APP_MODE ] &&
  [ -f /etc/config/LOG_LEVEL ] &&
  [ "$(cat /etc/config/APP_MODE)" = "production" ] &&
  [ "$(cat /etc/config/LOG_LEVEL)" = "debug" ]'
