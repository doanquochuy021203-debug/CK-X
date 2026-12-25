#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 05
k -n exercise-05 get netpol backend-policy >/dev/null
ready exercise-05 frontend
ready exercise-05 backend
ready exercise-05 attacker
backend_ip=$(k -n exercise-05 get pod backend -o jsonpath='{.status.podIP}')
[[ -n "$backend_ip" ]]
body=$(k -n exercise-05 exec frontend -- wget -qO- -T 3 "http://${backend_ip}")
grep -qi 'nginx' <<< "$body"
k -n exercise-05 exec frontend -- nslookup kubernetes.default.svc.cluster.local >/dev/null
denied=0
for _ in $(seq 1 6); do
  if ! k -n exercise-05 exec attacker -- wget -qO- -T 3 "http://${backend_ip}" >/dev/null 2>&1; then
    denied=1
    break
  fi
  sleep 2
done
if [[ "$denied" -ne 1 ]]; then
  echo "FAIL: attacker reached backend on ${backend_ip}:80"
  exit 1
fi
