#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 28

for ns in frontend backend database; do
  k get namespace "$ns" >/dev/null
done

fe_pod=$(k -n frontend get pods -l tier=frontend -o json | jq -er '
  [.items[] | select(
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")))] | .[0].metadata.name')

be_pod=$(k -n backend get pods -l tier=backend -o json | jq -er '
  [.items[] | select(
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")))] | .[0].metadata.name')

db_info=$(k -n database get pods -l tier=database -o json | jq -er '
  [.items[] | select(
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?redis:7[.]4-alpine$")))] |
  .[0] | [.metadata.name, ([.spec.containers[] | select(.image | test("^((docker[.]io/)?library/|docker[.]io/)?redis:7[.]4-alpine$")) | .name][0])] | @tsv')
IFS=$'\t' read -r db_pod redis_ctr <<<"$db_info"

# Verify Services and ready EndpointSlices.
check_svc() {
  local ns=$1 name=$2 port=$3
  k -n "$ns" get service "$name" -o json | jq -e --argjson p "$port" '
    (.spec.type // "ClusterIP") == "ClusterIP" and
    any(.spec.ports[]; .port == $p and (.protocol // "TCP") == "TCP")' >/dev/null
  k -n "$ns" get endpointslices -l "kubernetes.io/service-name=${name}" -o json | jq -e '
    ([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | length) >= 1' >/dev/null
}

check_svc frontend frontend-web 80
check_svc backend backend-api 8080
check_svc database database-redis 6379

# Verify all required ports are truly listening on loopback inside each pod (including real Redis RESP on 6379).
k -n frontend exec "$fe_pod" -- curl -fsS --max-time 2 -o /dev/null http://127.0.0.1:80/
k -n backend exec "$be_pod" -- wget -q -O /dev/null -T 2 http://127.0.0.1:8080/
k -n backend exec "$be_pod" -- wget -q -O /dev/null -T 2 http://127.0.0.1:9090/
k -n database exec "$db_pod" -c "$redis_ctr" -- redis-cli -h 127.0.0.1 -p 6379 PING | grep -qx "PONG"
# Verify port 6380 is listening via /proc/net/tcp{,6} (0x18EC == 6380, state 0A == LISTEN) regardless of Redis vs sidecar server.
k -n database exec "$db_pod" -c "$redis_ctr" -- sh -c 'awk "\$4==\"0A\" && \$2 ~ /:18EC$/ {found=1} END{exit !found}" /proc/net/tcp /proc/net/tcp6 2>/dev/null'
