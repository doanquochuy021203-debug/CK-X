#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 28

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
db_pod=$(ready_pod database tier=database)

k -n frontend exec "$fe_pod" -- sh -c 'if command -v nslookup >/dev/null 2>&1; then nslookup kubernetes.default.svc.cluster.local; else getent hosts kubernetes.default.svc.cluster.local; fi' >/dev/null
k -n backend exec "$be_pod" -- nslookup kubernetes.default.svc.cluster.local >/dev/null

# Pick a sidecar container with nslookup if present, otherwise check each container.
db_ctrs=$(k -n database get pod "$db_pod" -o jsonpath='{.spec.containers[*].name}')
dns_ok=0
for ctr in $db_ctrs; do
  if k -n database exec "$db_pod" -c "$ctr" -- sh -c 'if command -v nslookup >/dev/null 2>&1; then nslookup kubernetes.default.svc.cluster.local; else getent hosts kubernetes.default.svc.cluster.local; fi' >/dev/null 2>&1; then
    dns_ok=1
    break
  fi
done
[[ "$dns_ok" -eq 1 ]]
