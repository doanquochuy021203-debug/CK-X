#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 28

ready_pod() {
  local ns=$1 sel=$2
  k -n "$ns" get pods -l "$sel" -o json | jq -er '
    [.items[] | select(
      (.metadata.deletionTimestamp // "") == "" and
      any(.status.conditions[]?; .type == "Ready" and .status == "True"))] | .[0].metadata.name'
}

fe_pod=$(ready_pod frontend tier=frontend)
be_pod=$(ready_pod backend tier=backend)
db_info=$(k -n database get pods -l tier=database -o json | jq -er '
  [.items[] | select(
    (.metadata.deletionTimestamp // "") == "" and
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?redis:7[.]4-alpine$")))] |
  .[0] | [.metadata.name, .status.podIP, ([.spec.containers[] | select(.image | test("^((docker[.]io/)?library/|docker[.]io/)?redis:7[.]4-alpine$")) | .name][0])] | @tsv')
IFS=$'\t' read -r db_pod db_ip redis_ctr <<<"$db_info"
[[ -n "$db_pod" && -n "$db_ip" ]]

fe_ip=$(k -n frontend get pod "$fe_pod" -o jsonpath='{.status.podIP}')
be_ip=$(k -n backend get pod "$be_pod" -o jsonpath='{.status.podIP}')
[[ -n "$fe_ip" && -n "$be_ip" ]]

# Confirm every negative-test target port is actually listening so we never rely on connection refused.
k -n frontend exec "$fe_pod" -- curl -fsS --max-time 2 -o /dev/null http://127.0.0.1:80/
k -n backend exec "$be_pod" -- wget -q -O /dev/null -T 2 http://127.0.0.1:8080/
k -n backend exec "$be_pod" -- wget -q -O /dev/null -T 2 http://127.0.0.1:9090/
k -n database exec "$db_pod" -c "$redis_ctr" -- redis-cli -h 127.0.0.1 -p 6379 PING | grep -qx "PONG"
k -n database exec "$db_pod" -c "$redis_ctr" -- sh -c 'awk "\$4==\"0A\" && \$2 ~ /:18EC$/ {found=1} END{exit !found}" /proc/net/tcp /proc/net/tcp6 2>/dev/null'

assert_curl_timeout() {
  local ns=$1 pod=$2 url=$3 out rc start elapsed
  start=$SECONDS
  set +e
  out=$(k -n "$ns" exec "$pod" -- curl -sS --connect-timeout 3 --max-time 4 -o /dev/null "$url" 2>&1)
  rc=$?
  set -e
  elapsed=$((SECONDS - start))
  [[ "$rc" -ne 0 ]] || return 1
  if grep -Eqi 'refused|reset|empty reply' <<<"$out"; then
    return 1
  fi
  [[ "$rc" -eq 28 ]] || grep -Eqi 'timed out|timeout' <<<"$out" || [[ "$elapsed" -ge 3 ]]
}

# Drop -q so BusyBox wget preserves timeout/refusal stderr; also enforce elapsed time and reject RST/protocol errors.
assert_wget_timeout() {
  local ns=$1 pod=$2 ctr=$3 url=$4 out rc start elapsed
  local -a cflag=()
  [[ -n "$ctr" ]] && cflag=(-c "$ctr")
  start=$SECONDS
  set +e
  out=$(k -n "$ns" exec "$pod" "${cflag[@]}" -- wget -O /dev/null -T 3 "$url" 2>&1)
  rc=$?
  set -e
  elapsed=$((SECONDS - start))
  [[ "$rc" -ne 0 ]] || return 1
  if grep -Eqi 'connection refused|refused|reset|bad header|server returned error|error getting response|invalid|EOF|HTTP/' <<<"$out"; then
    return 1
  fi
  grep -Eqi 'timed out|timeout' <<<"$out" || [[ "$elapsed" -ge 3 ]]
}

assert_curl_timeout frontend "$fe_pod" "http://${be_ip}:9090/"
assert_curl_timeout frontend "$fe_pod" "http://${db_ip}:6379/"
assert_wget_timeout backend "$be_pod" "" "http://${fe_ip}:80/"
assert_wget_timeout backend "$be_pod" "" "http://${db_ip}:6380/"
assert_wget_timeout database "$db_pod" "$redis_ctr" "http://${fe_ip}:80/"
assert_wget_timeout database "$db_pod" "$redis_ctr" "http://${be_ip}:8080/"

# External namespace probe verifies default-deny ingress on all three namespaces.
probe_ns="q28-probe-$$"
cleanup() {
  k delete namespace "$probe_ns" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
}
trap cleanup EXIT

k create namespace "$probe_ns" >/dev/null
k -n "$probe_ns" run probe --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sleep 90 >/dev/null
ready "$probe_ns" probe 60s >/dev/null

assert_wget_timeout "$probe_ns" probe "" "http://${fe_ip}:80/"
assert_wget_timeout "$probe_ns" probe "" "http://${be_ip}:8080/"
assert_wget_timeout "$probe_ns" probe "" "http://${db_ip}:6379/"
