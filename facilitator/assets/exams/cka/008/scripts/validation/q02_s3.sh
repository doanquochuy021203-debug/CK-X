#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 02
ready exercise-02 logger
for _ in $(seq 1 6); do
  first_line=$(k -n exercise-02 exec logger -c app -- sh -c 'head -n 1 /var/log/app/app.log 2>/dev/null' || true)
  if [[ -n "$first_line" ]]; then
    sidecar_logs=$(k -n exercise-02 logs logger -c log-agent 2>/dev/null || true)
    if [[ -n "$sidecar_logs" ]] && grep -Fq -- "$first_line" <<< "$sidecar_logs"; then
      exit 0
    fi
  fi
  sleep 1
done
echo "FAIL: log-agent logs do not contain lines written to /var/log/app/app.log"
exit 1
