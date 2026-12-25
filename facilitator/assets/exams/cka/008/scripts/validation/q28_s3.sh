#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 28

# Fail fast if isolation policies are not present yet.
for ns in frontend backend database; do
  k -n "$ns" get networkpolicies -o json | jq -e '
    any(.items[]; (.spec.policyTypes // []) | index("Ingress") != null) and
    any(.items[]; (.spec.policyTypes // []) | index("Egress") != null)' >/dev/null
done

ready_pod() {
  local ns=$1 sel=$2
  k -n "$ns" get pods -l "$sel" -o json | jq -er '
    [.items[] | select(
      (.metadata.deletionTimestamp // "") == "" and
      any(.status.conditions[]?; .type == "Ready" and .status == "True"))] | .[0].metadata.name'
}

fe_pod=$(ready_pod frontend tier=frontend)
be_pod=$(ready_pod backend tier=backend)

# Allowed flows via Service DNS names: HTTP on 8080 and real Redis RESP PING -> +PONG on 6379.
k -n frontend exec "$fe_pod" -- curl -fsS --connect-timeout 3 --max-time 5 -o /dev/null http://backend-api.backend.svc.cluster.local:8080/
resp=$(k -n backend exec "$be_pod" -- sh -c 'printf "PING\r\nQUIT\r\n" | nc -w 3 database-redis.database.svc.cluster.local 6379' 2>&1)
grep -q '+PONG' <<<"$resp"
